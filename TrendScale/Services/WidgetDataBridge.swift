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

/// Result of reading the shared store; lets the widget explain *why* it has no data.
enum WidgetLoadResult {
    case loaded(WidgetSnapshot)
    /// App Group container could not be resolved (entitlement missing/stripped by signing).
    case containerUnavailable
    /// Container is reachable but the app has not published anything yet.
    case notSyncedYet
    /// App published, but the active profile has no weigh-ins.
    case noWeighIns
    case decodeFailed

    var snapshot: WidgetSnapshot? {
        if case .loaded(let s) = self { return s }
        return nil
    }

    var diagnostic: String? {
        switch self {
        case .loaded: return nil
        case .containerUnavailable: return "Shared container unavailable"
        case .notSyncedYet: return "Waiting for app to sync"
        case .noWeighIns: return "No weigh-ins found"
        case .decodeFailed: return "Snapshot unreadable"
        }
    }
}

/// Shared App Group bridge between the main TrendScale app and TrendScaleWidget extension.
/// Writes to BOTH the App Group container directory (`widget_snapshot.json`) and
/// `UserDefaults(suiteName:)`; reads from whichever is available.
enum WidgetDataBridge {
    static let appGroupIdentifier = "group.com.bigdaddycool74.TrendScale"
    private static let snapshotKey = "trendscale_widget_snapshot_v1"
    private static let emptyKey = "trendscale_widget_empty_v1"
    private static let fileName = "widget_snapshot.json"
    private static let emptyFileName = "widget_empty.marker"
    private static let log = Logger(subsystem: "com.bigdaddycool74.TrendScale", category: "WidgetDataBridge")

    /// Non-nil only when the App Group entitlement is actually granted to this process.
    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)
    }

    private static var defaults: UserDefaults? { UserDefaults(suiteName: appGroupIdentifier) }

    static func save(_ snapshot: WidgetSnapshot) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else {
            log.error("Failed to encode WidgetSnapshot")
            return
        }
        var wrote = false
        if let dir = containerURL {
            do {
                try data.write(to: dir.appendingPathComponent(fileName), options: .atomic)
                try? FileManager.default.removeItem(at: dir.appendingPathComponent(emptyFileName))
                wrote = true
            } catch {
                log.error("Container write failed: \(error.localizedDescription, privacy: .public)")
            }
        } else {
            log.error("App Group container unavailable for \(appGroupIdentifier, privacy: .public)")
        }
        if let d = defaults {
            d.set(data, forKey: snapshotKey)
            d.set(false, forKey: emptyKey)
            wrote = true
        }
        if !wrote { log.error("No shared store accepted the snapshot") }
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Marks the active profile as having no weigh-ins and removes any stale snapshot.
    static func clear() {
        if let dir = containerURL {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(fileName))
            try? Data("empty".utf8).write(to: dir.appendingPathComponent(emptyFileName), options: .atomic)
        }
        if let d = defaults {
            d.removeObject(forKey: snapshotKey)
            d.set(true, forKey: emptyKey)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func loadResult() -> WidgetLoadResult {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let dir = containerURL

        var sawData = false
        if let dir, let data = try? Data(contentsOf: dir.appendingPathComponent(fileName)) {
            sawData = true
            if let s = try? decoder.decode(WidgetSnapshot.self, from: data) { return .loaded(s) }
        }
        if let data = defaults?.data(forKey: snapshotKey) {
            sawData = true
            if let s = try? decoder.decode(WidgetSnapshot.self, from: data) { return .loaded(s) }
        }
        if sawData { return .decodeFailed }

        guard let dir else { return .containerUnavailable }
        if FileManager.default.fileExists(atPath: dir.appendingPathComponent(emptyFileName).path)
            || defaults?.bool(forKey: emptyKey) == true {
            return .noWeighIns
        }
        return .notSyncedYet
    }

    static func load() -> WidgetSnapshot? { loadResult().snapshot }
}