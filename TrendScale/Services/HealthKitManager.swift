import Foundation
import HealthKit
import SwiftData
import Observation

/// Manages Apple Health (HealthKit) two-way bodyMass sync and optional height auto-fill.
/// All HealthKit calls are strictly guarded by `HKHealthStore.isHealthDataAvailable()`.
@MainActor
@Observable
final class HealthKitManager {
    static let shared = HealthKitManager()

    var isHealthDataAvailable: Bool = HKHealthStore.isHealthDataAvailable()
    var isConnected: Bool = false
    var isSyncing: Bool = false
    var lastSyncDate: Date? = nil
    var lastSyncSummary: String = ""
    var errorMessage: String? = nil

    @ObservationIgnored private let healthStore: HKHealthStore? = HKHealthStore.isHealthDataAvailable() ? HKHealthStore() : nil
    @ObservationIgnored private var observerQuery: HKObserverQuery? = nil
    @ObservationIgnored private var observedProfileId: UUID? = nil
    @ObservationIgnored private var observedProfile: UserProfile? = nil
    @ObservationIgnored private var observedContext: ModelContext? = nil

    private static let connectedKey = "trendscale_hk_connected"
    private static let lastSyncKey = "trendscale_hk_last_sync"
    private static let anchorKey = "trendscale_hk_bodymass_anchor"

    private init() {
        self.isConnected = UserDefaults.standard.bool(forKey: HealthKitManager.connectedKey)
        self.lastSyncDate = UserDefaults.standard.object(forKey: HealthKitManager.lastSyncKey) as? Date
    }

    // MARK: - Authorization & Full Historical Import

    /// Requests read & write HealthKit authorization for bodyMass and height,
    /// then performs a full historical import of all Apple Health weight samples.
    func connectAndFullImport(for profile: UserProfile, context: ModelContext) async {
        guard HKHealthStore.isHealthDataAvailable(), let store = healthStore else {
            errorMessage = "Apple Health is not available on this device."
            return
        }

        isSyncing = true
        errorMessage = nil

        let bodyMassType = HKQuantityType(.bodyMass)
        let heightType = HKQuantityType(.height)
        let shareTypes: Set<HKSampleType> = [bodyMassType, heightType]
        let readTypes: Set<HKObjectType> = [bodyMassType, heightType]

        do {
            try await store.requestAuthorization(toShare: shareTypes, read: readTypes)
            isConnected = true
            UserDefaults.standard.set(true, forKey: Self.connectedKey)

            // 1. Optional height auto-fill for BMI
            let importedHeight = await importLatestHeightIfAvailable(for: profile, store: store)

            // 2. Full historical import of all bodyMass samples (sorted ascending, no limit)
            let (added, skipped) = try await performFullHistoricalImport(for: profile, context: context, store: store)

            // 3. Prime anchor & start live HKObserverQuery
            await startObservingBodyMass(for: profile, context: context)

            let now = Date()
            lastSyncDate = now
            UserDefaults.standard.set(now, forKey: Self.lastSyncKey)

            var msg = "Imported \(added) weigh-in(s) (\(skipped) already synced)."
            if let cm = importedHeight {
                msg += " Height updated to \(Int(cm.rounded())) cm."
            }
            lastSyncSummary = msg

            // Publish fresh widget snapshot after merge
            WidgetSnapshotSync.publish(for: profile)
        } catch {
            errorMessage = "Apple Health sync failed: \(error.localizedDescription)"
        }

        isSyncing = false
    }

    /// Manual "Sync Apple Health Now" action from Settings.
    func syncNow(for profile: UserProfile, context: ModelContext) async {
        guard HKHealthStore.isHealthDataAvailable() else {
            errorMessage = "Apple Health is not available on this device."
            return
        }
        await connectAndFullImport(for: profile, context: context)
    }

    // MARK: - Full Historical HKSampleQuery (No Limit, Ascending)

    private func performFullHistoricalImport(
        for profile: UserProfile,
        context: ModelContext,
        store: HKHealthStore
    ) async throws -> (added: Int, skipped: Int) {
        let bodyMassType = HKQuantityType(.bodyMass)
        let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)

        let samples: [HKQuantitySample] = try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: bodyMassType,
                predicate: nil,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [sortDescriptor]
            ) { _, results, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let quantitySamples = (results as? [HKQuantitySample]) ?? []
                continuation.resume(returning: quantitySamples)
            }
            store.execute(query)
        }

        return mergeSamples(samples, into: profile, context: context)
    }

    // MARK: - Optional Height Auto-Fill

    private func importLatestHeightIfAvailable(for profile: UserProfile, store: HKHealthStore) async -> Double? {
        let heightType = HKQuantityType(.height)
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)

        let latestHeightCm: Double? = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: heightType,
                predicate: nil,
                limit: 1,
                sortDescriptors: [sort]
            ) { _, results, _ in
                guard let sample = results?.first as? HKQuantitySample else {
                    continuation.resume(returning: nil)
                    return
                }
                let meters = sample.quantity.doubleValue(for: .meter())
                let cm = meters * 100.0
                continuation.resume(returning: (cm >= 90 && cm <= 250) ? cm : nil)
            }
            store.execute(query)
        }

        if let cm = latestHeightCm {
            profile.heightCm = (cm * 10).rounded() / 10.0
        }
        return latestHeightCm
    }

    // MARK: - Live Two-Way Sync: Write / Edit Sample to Apple Health

    /// Writes a newly logged or edited WeightEntry to Apple Health.
    /// If the entry previously had an Apple Health UUID owned by TrendScale, attempts to replace it cleanly.
    func syncEntryToAppleHealth(_ entry: WeightEntry, previousAppleHealthId: String? = nil) async {
        guard HKHealthStore.isHealthDataAvailable(), isConnected, let store = healthStore else {
            return
        }

        let bodyMassType = HKQuantityType(.bodyMass)
        guard store.authorizationStatus(for: bodyMassType) == .sharingAuthorized else {
            return
        }

        // If editing an existing synced entry, best-effort delete prior TrendScale-owned sample
        if let oldIdString = previousAppleHealthId, let oldUUID = UUID(uuidString: oldIdString) {
            await deleteOwnedSample(uuid: oldUUID, type: bodyMassType, store: store)
        }

        let quantity = HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: entry.weightKg)
        let metadata: [String: Any] = [
            HKMetadataKeyExternalUUID: entry.id.uuidString,
            HKMetadataKeySyncIdentifier: entry.id.uuidString,
            HKMetadataKeySyncVersion: Int(Date().timeIntervalSince1970)
        ]

        let sample = HKQuantitySample(
            type: bodyMassType,
            quantity: quantity,
            start: entry.date,
            end: entry.date,
            metadata: metadata
        )

        do {
            try await store.save(sample)
            entry.appleHealthId = sample.uuid.uuidString
            entry.updatedAt = Date()
        } catch {
            // Non-fatal: keep SwiftData entry intact even if HealthKit write fails
            errorMessage = "Saved locally, but Apple Health write failed: \(error.localizedDescription)"
        }
    }

    /// Best-effort deletion of a HealthKit sample owned by TrendScale when deleted or edited.
    func deleteEntryFromAppleHealth(_ entry: WeightEntry) async {
        guard HKHealthStore.isHealthDataAvailable(),
              isConnected,
              let store = healthStore,
              let idString = entry.appleHealthId,
              let uuid = UUID(uuidString: idString) else {
            return
        }
        let bodyMassType = HKQuantityType(.bodyMass)
        guard store.authorizationStatus(for: bodyMassType) == .sharingAuthorized else {
            return
        }
        await deleteOwnedSample(uuid: uuid, type: bodyMassType, store: store)
    }

    private func deleteOwnedSample(uuid: UUID, type: HKQuantityType, store: HKHealthStore) async {
        let predicate = HKQuery.predicateForObject(with: uuid)
        let matching: [HKSample] = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: 1, sortDescriptors: nil) { _, results, _ in
                continuation.resume(returning: results ?? [])
            }
            store.execute(query)
        }
        for sample in matching {
            try? await store.delete(sample)
        }
    }

    // MARK: - Live Incoming Sync: HKObserverQuery + HKAnchoredObjectQuery

    /// Starts an HKObserverQuery on bodyMass and runs an immediate anchored pull so smart-scale
    /// entries written while TrendScale was closed import automatically.
    func startObservingBodyMass(for profile: UserProfile, context: ModelContext) async {
        guard HKHealthStore.isHealthDataAvailable(), isConnected, let store = healthStore else {
            return
        }

        // Keep main-actor references so the @Sendable HKObserverQuery callback never captures non-Sendable types
        observedProfile = profile
        observedContext = context

        // Run an immediate anchored fetch on launch / foreground
        await fetchAnchoredUpdates(for: profile, context: context)

        // Avoid duplicating observer for the same profile
        if observerQuery != nil && observedProfileId == profile.id {
            return
        }

        if let existing = observerQuery {
            store.stop(existing)
            observerQuery = nil
        }

        let bodyMassType = HKQuantityType(.bodyMass)
        let query = HKObserverQuery(sampleType: bodyMassType, predicate: nil) { [weak self] _, completionHandler, error in
            guard error == nil else {
                completionHandler()
                return
            }
            Task { @MainActor [weak self] in
                if let self, let activeProfile = self.observedProfile, let activeContext = self.observedContext {
                    await self.fetchAnchoredUpdates(for: activeProfile, context: activeContext)
                }
                completionHandler()
            }
        }

        observerQuery = query
        observedProfileId = profile.id
        store.execute(query)
    }

    func fetchAnchoredUpdates(for profile: UserProfile, context: ModelContext) async {
        guard HKHealthStore.isHealthDataAvailable(), isConnected, let store = healthStore else {
            return
        }

        let bodyMassType = HKQuantityType(.bodyMass)
        let savedAnchor = loadAnchor()

        let result: (samples: [HKQuantitySample], newAnchor: HKQueryAnchor?) = await withCheckedContinuation { continuation in
            let anchoredQuery = HKAnchoredObjectQuery(
                type: bodyMassType,
                predicate: nil,
                anchor: savedAnchor,
                limit: HKObjectQueryNoLimit
            ) { _, addedObjects, _, newAnchor, _ in
                let quantitySamples = (addedObjects as? [HKQuantitySample]) ?? []
                continuation.resume(returning: (quantitySamples, newAnchor))
            }
            store.execute(anchoredQuery)
        }

        if let newAnchor = result.newAnchor {
            saveAnchor(newAnchor)
        }

        guard !result.samples.isEmpty else { return }
        let (added, _) = mergeSamples(result.samples, into: profile, context: context)
        if added > 0 {
            let now = Date()
            lastSyncDate = now
            UserDefaults.standard.set(now, forKey: Self.lastSyncKey)
            lastSyncSummary = "Auto-imported \(added) new weigh-in(s) from Apple Health."
            WidgetSnapshotSync.publish(for: profile)
        }
    }

    // MARK: - Deduplication & Merge

    private func mergeSamples(
        _ samples: [HKQuantitySample],
        into profile: UserProfile,
        context: ModelContext
    ) -> (added: Int, skipped: Int) {
        let existing = profile.entries ?? []
        var existingHealthIds = Set(existing.compactMap(\.appleHealthId).filter { !$0.isEmpty })
        var existingRecords: [(entry: WeightEntry, ts: TimeInterval, kg: Double)] = existing.map {
            ($0, $0.date.timeIntervalSince1970, $0.weightKg)
        }

        var addedCount = 0
        var skippedCount = 0

        for sample in samples {
            let uuidString = sample.uuid.uuidString
            let weightKg = sample.quantity.doubleValue(for: .gramUnit(with: .kilo))
            guard weightKg >= 15.0 && weightKg <= 450.0 else { continue }

            // 1. Exact UUID match
            if existingHealthIds.contains(uuidString) {
                skippedCount += 1
                continue
            }

            // 2. Timestamp + weight match (prevents duplicates from CSV imports or manual entry)
            let sampleTs = sample.startDate.timeIntervalSince1970
            if let matchIdx = existingRecords.firstIndex(where: {
                abs($0.ts - sampleTs) <= 60.0 && abs($0.kg - weightKg) <= 0.15
            }) {
                // Backfill appleHealthId if missing on local entry
                if existingRecords[matchIdx].entry.appleHealthId == nil {
                    existingRecords[matchIdx].entry.appleHealthId = uuidString
                }
                existingHealthIds.insert(uuidString)
                skippedCount += 1
                continue
            }

            // 3. Same-minute timestamp match (guard against double weigh-in writebacks)
            if existingRecords.contains(where: { abs($0.ts - sampleTs) <= 10.0 }) {
                skippedCount += 1
                continue
            }

            let sourceName = sample.sourceRevision.source.name
            let note = sourceName.isEmpty || sourceName == "TrendScale" ? "" : "Synced via \(sourceName)"

            let newEntry = WeightEntry(
                weightKg: weightKg,
                date: sample.startDate,
                note: note,
                appleHealthId: uuidString,
                source: "healthkit",
                profile: profile
            )
            context.insert(newEntry)

            existingHealthIds.insert(uuidString)
            existingRecords.append((newEntry, sampleTs, weightKg))
            addedCount += 1
        }

        if addedCount > 0 {
            try? context.save()
        }

        return (addedCount, skippedCount)
    }

    // MARK: - Anchor Persistence

    private func saveAnchor(_ anchor: HKQueryAnchor) {
        if let data = try? NSKeyedArchiver.archivedData(withRootObject: anchor, requiringSecureCoding: true) {
            UserDefaults.standard.set(data, forKey: Self.anchorKey)
        }
    }

    private func loadAnchor() -> HKQueryAnchor? {
        guard let data = UserDefaults.standard.data(forKey: Self.anchorKey) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: data)
    }
}
