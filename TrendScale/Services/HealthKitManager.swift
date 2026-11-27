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

    /// Detects if the app binary was re-signed with a different app's Bundle ID (which causes
    /// Apple Health to attribute TrendScale's writes to that other app's Source name).
    var signingBundleIdWarning: String? {
        guard let bid = Bundle.main.bundleIdentifier, !bid.isEmpty else { return nil }
        if !bid.localizedCaseInsensitiveContains("trendscale") {
            return "Currently signed as \"\(bid)\". Apple Health labels the Source using the signing Bundle ID—re-sign with com.bigdaddycool74.TrendScale so Health attributes entries to TrendScale."
        }
        return nil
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
            UserDefaults.standard.set(true, forKey: HealthKitManager.connectedKey)

            // Clear any stale anchor so a manual sync always scans full Apple Health history
            UserDefaults.standard.removeObject(forKey: HealthKitManager.anchorKey)

            // 1. Optional height auto-fill for BMI
            let importedHeight = await importLatestHeightIfAvailable(for: profile, store: store)

            // 2. Full historical import of all bodyMass samples (sorted ascending, no limit)
            let stats = try await performFullHistoricalImport(for: profile, context: context, store: store)

            // 3. Prime fresh anchor & start live HKObserverQuery
            await startObservingBodyMass(for: profile, context: context, skipAutoFullHeal: true)

            let now = Date()
            lastSyncDate = now
            UserDefaults.standard.set(now, forKey: HealthKitManager.lastSyncKey)

            if stats.totalFound == 0 {
                lastSyncSummary = "0 weight samples returned from Apple Health. Check iOS Settings → Health → Data Access & Devices to verify Weight read permission is enabled."
            } else {
                var msg = "Found \(stats.totalFound) in Apple Health: +\(stats.added) imported, \(stats.skipped) already synced."
                if let cm = importedHeight {
                    msg += " Height: \(Int(cm.rounded())) cm."
                }
                lastSyncSummary = msg
            }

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
    ) async throws -> (totalFound: Int, added: Int, skipped: Int) {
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

        let (added, skipped) = mergeSamples(samples, into: profile, context: context)
        return (samples.count, added, skipped)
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

    /// Writes a newly logged or edited WeightEntry to Apple Health with explicit TrendScale HKDevice metadata.
    func syncEntryToAppleHealth(_ entry: WeightEntry, previousAppleHealthId: String? = nil) async {
        guard HKHealthStore.isHealthDataAvailable(), isConnected, let store = healthStore else {
            return
        }

        let bodyMassType = HKQuantityType(.bodyMass)
        guard store.authorizationStatus(for: bodyMassType) == .sharingAuthorized else {
            return
        }

        // If editing an existing synced entry, best-effort delete prior app-owned sample
        if let oldIdString = previousAppleHealthId, let oldUUID = UUID(uuidString: oldIdString) {
            await deleteOwnedSample(uuid: oldUUID, type: bodyMassType, store: store)
        }

        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.5"
        let device = HKDevice(
            name: "TrendScale",
            manufacturer: "TrendScale",
            model: "iOS",
            hardwareVersion: nil,
            firmwareVersion: nil,
            softwareVersion: appVersion,
            localIdentifier: Bundle.main.bundleIdentifier,
            udiDeviceIdentifier: nil
        )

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
            device: device,
            metadata: metadata
        )

        do {
            try await store.save(sample)
            entry.appleHealthId = sample.uuid.uuidString
            entry.updatedAt = Date()
        } catch {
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

    /// Starts an HKObserverQuery on bodyMass and pulls updates.
    /// If HealthKit is connected but the active profile currently has 0 local entries,
    /// automatically resets the anchor and runs a full historical import so data never stays missing.
    func startObservingBodyMass(
        for profile: UserProfile,
        context: ModelContext,
        skipAutoFullHeal: Bool = false
    ) async {
        guard HKHealthStore.isHealthDataAvailable(), isConnected, let store = healthStore else {
            return
        }

        // Keep main-actor references so the @Sendable HKObserverQuery callback never captures non-Sendable types
        observedProfile = profile
        observedContext = context

        // Auto-heal: if connected to HealthKit yet local profile has 0 entries, reset anchor & re-import full history
        if !skipAutoFullHeal && (profile.entries ?? []).isEmpty {
            UserDefaults.standard.removeObject(forKey: HealthKitManager.anchorKey)
            if let stats = try? await performFullHistoricalImport(for: profile, context: context, store: store),
               stats.added > 0 {
                let now = Date()
                lastSyncDate = now
                UserDefaults.standard.set(now, forKey: HealthKitManager.lastSyncKey)
                lastSyncSummary = "Restored \(stats.added) weigh-in(s) from Apple Health."
                WidgetSnapshotSync.publish(for: profile)
            }
        }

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
            UserDefaults.standard.set(now, forKey: HealthKitManager.lastSyncKey)
            lastSyncSummary = "Auto-imported \(added) new weigh-in(s) from Apple Health."
            WidgetSnapshotSync.publish(for: profile)
        }
    }

    // MARK: - Deduplication & Bidirectional SwiftData Relationship Merge

    private func mergeSamples(
        _ samples: [HKQuantitySample],
        into profile: UserProfile,
        context: ModelContext
    ) -> (added: Int, skipped: Int) {
        // Fetch all persisted WeightEntry rows directly from SwiftData to avoid stale relationship faults
        let allPersisted = (try? context.fetch(FetchDescriptor<WeightEntry>())) ?? (profile.entries ?? [])
        let existing = allPersisted.filter { $0.profile?.id == profile.id }

        var existingHealthIds = Set(existing.compactMap(\.appleHealthId).filter { !$0.isEmpty })
        var existingRecords: [(entry: WeightEntry, ts: TimeInterval, kg: Double)] = existing.map {
            ($0, $0.date.timeIntervalSince1970, $0.weightKg)
        }
        var profileEntries = profile.entries ?? []
        var profileEntryIds = Set(profileEntries.map(\.id))

        let ownBundleId = Bundle.main.bundleIdentifier ?? ""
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
                if existingRecords[matchIdx].entry.appleHealthId == nil {
                    existingRecords[matchIdx].entry.appleHealthId = uuidString
                }
                existingHealthIds.insert(uuidString)
                skippedCount += 1
                continue
            }

            // 3. Same-10s timestamp match (guard against double writebacks)
            if existingRecords.contains(where: { abs($0.ts - sampleTs) <= 10.0 }) {
                skippedCount += 1
                continue
            }

            let sourceBundle = sample.sourceRevision.source.bundleIdentifier
            let sourceName = sample.sourceRevision.source.name
            let isOwnApp = (!ownBundleId.isEmpty && sourceBundle == ownBundleId) || sourceName == "TrendScale" || sample.device?.name == "TrendScale"
            let note = (isOwnApp || sourceName.isEmpty) ? "" : "Synced via \(sourceName)"

            let newEntry = WeightEntry(
                weightKg: weightKg,
                date: sample.startDate,
                note: note,
                appleHealthId: uuidString,
                source: "healthkit",
                profile: profile
            )
            context.insert(newEntry)

            // Maintain BOTH sides of the SwiftData relationship explicitly
            if !profileEntryIds.contains(newEntry.id) {
                profileEntries.append(newEntry)
                profileEntryIds.insert(newEntry.id)
            }

            existingHealthIds.insert(uuidString)
            existingRecords.append((newEntry, sampleTs, weightKg))
            addedCount += 1
        }

        if addedCount > 0 {
            profile.entries = profileEntries
            try? context.save()
        }

        return (addedCount, skippedCount)
    }

    // MARK: - Anchor Persistence

    private func saveAnchor(_ anchor: HKQueryAnchor) {
        if let data = try? NSKeyedArchiver.archivedData(withRootObject: anchor, requiringSecureCoding: true) {
            UserDefaults.standard.set(data, forKey: HealthKitManager.anchorKey)
        }
    }

    private func loadAnchor() -> HKQueryAnchor? {
        guard let data = UserDefaults.standard.data(forKey: HealthKitManager.anchorKey) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: data)
    }
}
