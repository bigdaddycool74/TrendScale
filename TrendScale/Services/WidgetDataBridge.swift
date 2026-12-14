import Foundation
import WidgetKit
import OSLog

/// Lightweight JSON payload written to the shared App Group container so
/// Home Screen and Lock Screen WidgetKit views always reflect the latest trend.
/// This file is compiled into both `TrendScale` and `TrendScaleWidget`.
struct WidgetSnapshot: Codable, Equatable {
    let smoothedWeight: Double
    let rawWeight: Double
    let tenDayBest: Double
    let weeklyRate: Double?
    let unit: String // "kg" or "lbs"
    let nextMilestoneWeight: Double?
    let milestoneProgress: Double // 0.0...1.0
    let finalGoalWeight: Double
    let projectedGoalDate: Date?
    let accentColorHex: String
    let milestoneIndex: Int?
    let milestoneTotal: Int?
    let profileName: String
    let updatedAt: Date

    var formattedSmoothed: String {
        String(format: "%.1f", smoothedWeight)
    }

    var formattedSmoothedWithUnit: String {
        String(format: "%.1f %@", smoothedWeight, unit)
    }

    var formattedTenDayBest: String {
        String(format: "%.1f %@", tenDayBest, unit)
    }

    var formattedNextMilestone: String {
        guard let next = nextMilestoneWeight else { return "Goal Met" }
        return String(format: "%.1f %@", next, unit)
    }

    var formattedFinalGoal: String {
        String(format: "%.1f %@", finalGoalWeight, unit)
    }

    var formattedWeeklyRate: String {
        guard let rate = weeklyRate else { return "— \(unit)/wk" }
        let sign = rate > 0.005 ? "+" : (rate < -0.005 ? "-" : "")
        return String(format: "%@%.2f %@/wk", sign, abs(rate), unit)
    }

    var formattedWeeklyRateShort: String {
        guard let rate = weeklyRate else { return "—" }
        let sign = rate > 0.005 ? "+" : (rate < -0.005 ? "-" : "")
        return String(format: "%@%.1f %@/wk", sign, abs(rate), unit)
    }

    var isFavorableRate: Bool {
        guard let rate = weeklyRate else { return true }
        let isLosingGoal = finalGoalWeight <= smoothedWeight
        return isLosingGoal ? rate <= 0.02 : rate >= -0.02
    }

    /// Compares all rendered widget fields (ignoring `updatedAt`) to avoid burning WidgetKit's daily reload budget.
    func isContentEquivalent(to other: WidgetSnapshot) -> Bool {
        func approx(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.005 }
        func approxOpt(_ a: Double?, _ b: Double?) -> Bool {
            switch (a, b) {
            case (nil, nil): return true
            case let (x?, y?): return abs(x - y) < 0.005
            default: return false
            }
        }
        let sameETA: Bool = {
            switch (projectedGoalDate, other.projectedGoalDate) {
            case (nil, nil): return true
            case let (a?, b?): return abs(a.timeIntervalSince(b)) < 3600
            default: return false
            }
        }()
        return approx(smoothedWeight, other.smoothedWeight)
            && approx(rawWeight, other.rawWeight)
            && approx(tenDayBest, other.tenDayBest)
            && approxOpt(weeklyRate, other.weeklyRate)
            && unit == other.unit
            && approxOpt(nextMilestoneWeight, other.nextMilestoneWeight)
            && approx(milestoneProgress, other.milestoneProgress)
            && approx(finalGoalWeight, other.finalGoalWeight)
            && sameETA
            && accentColorHex == other.accentColorHex
            && milestoneIndex == other.milestoneIndex
            && milestoneTotal == other.milestoneTotal
            && profileName == other.profileName
    }

    #if DEBUG
    /// Preview-only sample data. Never used by production timeline entries.
    static let placeholder = WidgetSnapshot(
        smoothedWeight: 82.4,
        rawWeight: 82.1,
        tenDayBest: 81.9,
        weeklyRate: -0.56,
        unit: "kg",
        nextMilestoneWeight: 81.0,
        milestoneProgress: 0.68,
        finalGoalWeight: 78.0,
        projectedGoalDate: Calendar.current.date(byAdding: .day, value: 58, to: Date()),
        accentColorHex: "#3B82F6",
        milestoneIndex: 7,
        milestoneTotal: 10,
        profileName: "TrendScale",
        updatedAt: Date()
    )
    #endif
}

/// Shared App Group bridge between the main TrendScale app and TrendScaleWidget extension.
/// Both targets use the same suite name, key, and ISO-8601 JSON encoding.
enum WidgetDataBridge {
    static let appGroupIdentifier = "group.com.bigdaddycool74.TrendScale"
    private static let snapshotKey = "trendscale_widget_snapshot_v1"
    private static let log = Logger(subsystem: "com.bigdaddycool74.TrendScale", category: "WidgetDataBridge")

    private static var sharedDefaults: UserDefaults? {
        let defaults = UserDefaults(suiteName: appGroupIdentifier)
        if defaults == nil {
            log.error("App Group \(appGroupIdentifier, privacy: .public) is unavailable; widget data cannot be shared.")
        }
        return defaults
    }

    /// Writes the snapshot to the shared App Group and always asks WidgetKit to reload.
    static func save(_ snapshot: WidgetSnapshot) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        do {
            let data = try encoder.encode(snapshot)
            guard let defaults = sharedDefaults else { return }
            defaults.set(data, forKey: snapshotKey)
        } catch {
            log.error("Failed to encode WidgetSnapshot: \(error.localizedDescription, privacy: .public)")
            return
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Removes the stored snapshot (e.g. active profile has no weigh-ins) so widgets never show stale figures.
    static func clear() {
        sharedDefaults?.removeObject(forKey: snapshotKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func load() -> WidgetSnapshot? {
        guard let data = sharedDefaults?.data(forKey: snapshotKey) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(WidgetSnapshot.self, from: data)
        } catch {
            log.error("Failed to decode WidgetSnapshot: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}