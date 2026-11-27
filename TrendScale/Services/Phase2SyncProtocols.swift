import Foundation
import SwiftData

// MARK: - Phase 2 Integration Protocols (HealthKit, CloudKit, WidgetKit)

/// Phase 2 HealthKit sync boundary.
/// `WeightEntry.appleHealthId` is already persisted for lossless two-way deduplication.
protocol HealthKitSyncProviding {
    var isAuthorized: Bool { get }
    func requestAuthorization() async throws
    func pullBodyMassSamples(since date: Date?) async throws -> [CSVImportRow]
    func pushWeightEntry(_ entry: WeightEntry) async throws -> String
}

/// Phase 2 CloudKit sync boundary.
/// SwiftData `WeightEntry` & `UserProfile` models already satisfy CloudKit constraints
/// (no unique attributes, all properties defaulted/optional, optional relationships).
protocol CloudKitSyncProviding {
    var isCloudSyncEnabled: Bool { get set }
    var lastSyncDate: Date? { get }
    func triggerManualSync() async throws
}

/// Phase 2 WidgetKit App Group snapshot contract.
struct WidgetTrendSnapshot: Codable {
    let profileName: String
    let unitRaw: String
    let accentThemeRaw: String
    let currentTrendKg: Double
    let latestRawKg: Double
    let weeklyRate7dKg: Double?
    let goalWeightKg: Double
    let nextMilestoneKg: Double?
    let updatedAt: Date
}

protocol WidgetSnapshotPublishing {
    func publish(snapshot: WidgetTrendSnapshot)
}

// MARK: - Phase 1 No-Op Stubs (Clean Architecture Placeholders)

final class StubHealthKitSyncProvider: HealthKitSyncProviding {
    var isAuthorized: Bool { false }
    func requestAuthorization() async throws {}
    func pullBodyMassSamples(since date: Date?) async throws -> [CSVImportRow] { [] }
    func pushWeightEntry(_ entry: WeightEntry) async throws -> String { UUID().uuidString }
}

final class StubCloudKitSyncProvider: CloudKitSyncProviding {
    var isCloudSyncEnabled: Bool = false
    var lastSyncDate: Date? = nil
    func triggerManualSync() async throws {}
}

final class StubWidgetSnapshotPublisher: WidgetSnapshotPublishing {
    func publish(snapshot: WidgetTrendSnapshot) {
        // Phase 2: Write JSON snapshot to App Group UserDefaults and call WidgetCenter.shared.reloadAllTimelines()
    }
}

// MARK: - Realistic Sample Data Generator

enum SampleDataSeeder {
    /// Generates ~110 days of realistic weight-loss weigh-ins with authentic daily fluctuations,
    /// subtle weekend water-weight bumps, and notes.
    static func seedSampleEntries(for profile: UserProfile, context: ModelContext) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let startKg = 92.4
        let goalKg = 78.0

        profile.startWeightKg = startKg
        profile.goalWeightKg = goalKg
        profile.heightCm = 178.0
        profile.startDate = nil
        profile.commitmentTargetDate = calendar.date(byAdding: .day, value: 84, to: today)

        let notesByDayOffset: [Int: String] = [
            108: "Starting baseline weigh-in",
            92: "Started 10k steps daily",
            76: "Post-dinner salty meal",
            61: "New month check-in",
            45: "After long weekend trip",
            28: "Morning fasted — feeling great",
            14: "Consistent sleep & hydration",
            3: "Post-run weigh-in",
            0: "Morning fasted"
        ]

        // Deterministic pseudo-random fluctuation for consistent, realistic curves
        var currentTrueWeight = startKg
        let totalDays = 108

        for daysAgo in stride(from: totalDays, through: 0, by: -1) {
            // Skip ~15% of days realistically (people occasionally miss weigh-ins)
            if daysAgo > 4 && (daysAgo * 7 + 3) % 13 == 0 { continue }

            guard let date = calendar.date(byAdding: .day, value: -daysAgo, to: today),
                  let morningDate = calendar.date(bySettingHour: 7, minute: 20 + (daysAgo % 25), second: 0, of: date) else {
                continue
            }

            // Gradual ~0.088 kg/day fat loss (~0.62 kg/wk) with realistic plateau weeks
            let progressDay = totalDays - daysAgo
            let dailyDrop = (progressDay > 55 && progressDay < 66) ? 0.025 : 0.088
            if daysAgo < totalDays {
                currentTrueWeight -= dailyDrop
            }

            // Realistic water/sodium fluctuation (-0.65 kg to +0.85 kg)
            let wave1 = sin(Double(daysAgo) * 0.75) * 0.38
            let wave2 = cos(Double(daysAgo) * 1.9) * 0.24
            let weekendBump = (calendar.component(.weekday, from: morningDate) == 1 || calendar.component(.weekday, from: morningDate) == 2) ? 0.28 : 0.0
            let rawKg = ((currentTrueWeight + wave1 + wave2 + weekendBump) * 10).rounded() / 10.0

            let entry = WeightEntry(
                weightKg: rawKg,
                date: morningDate,
                note: notesByDayOffset[daysAgo] ?? "",
                source: "manual",
                profile: profile
            )
            context.insert(entry)
            if profile.entries == nil {
                profile.entries = [entry]
            } else {
                profile.entries?.append(entry)
            }
        }
    }
}
