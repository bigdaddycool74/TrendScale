import Foundation
import Security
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

    var formattedRaw: String {
        String(format: "%.1f", rawWeight)
    }

    var formattedRawWithUnit: String {
        String(format: "%.1f %@", rawWeight, unit)
    }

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
/// Mirrors PrayerApp's FlareStore-proven multi-channel sync:
/// 1. App Group Container JSON File (`group.07ebc045030d1934.1/trendscale_widget_snapshot.json`)
/// 2. App Group UserDefaults (`UserDefaults(suiteName:)` across candidate groups)
/// 3. Shared Keychain (`kSecClassGenericPassword`, scoped to TrendScale)
enum WidgetDataBridge {
    /// Pre-provisioned App Group identifier from the FlareStore signing certificate (matches PrayerApp).
    static let primaryGroupIdentifier = "group.07ebc045030d1934.1"
    /// Legacy App Group fallback identifier for Xcode / custom profiles.
    static let legacyGroupIdentifier = "group.com.bigdaddycool74.TrendScale"
    static let appGroupIdentifier = primaryGroupIdentifier

    private static let snapshotKey = "trendscale_widget_snapshot_v1"
    private static let emptyKey = "trendscale_widget_empty_v1"
    private static let fileName = "trendscale_widget_snapshot.json"
    private static let emptyFileName = "trendscale_widget_empty.marker"
    private static let keychainService = "com.bigdaddycool74.trendscale.shared.widget.v1"
    private static let keychainAccount = "trendscaleWidgetSnapshot"
    private static let widgetKind = "TrendScaleWidget"
    private static let log = Logger(subsystem: "com.bigdaddycool74.TrendScale", category: "WidgetDataBridge")

    /// Candidate App Group identifiers: FlareStore pre-provisioned group first,
    /// followed by `group.com.bigdaddycool74.TrendScale`, `ALTAppGroups`, `embedded.mobileprovision`, and derived bundle ID.
    static var candidateGroupIdentifiers: [String] {
        var ids: [String] = [primaryGroupIdentifier, legacyGroupIdentifier]

        if let altGroups = Bundle.main.infoDictionary?["ALTAppGroups"] as? [String] {
            for group in altGroups where !group.isEmpty && !ids.contains(group) {
                ids.append(group)
            }
        }

        for group in provisionedAppGroups() where !group.isEmpty && !ids.contains(group) {
            ids.append(group)
        }

        if let bundleID = Bundle.main.bundleIdentifier, !bundleID.isEmpty {
            let baseID: String
            if let range = bundleID.range(of: ".TrendScaleWidget", options: [.backwards, .caseInsensitive]) {
                baseID = String(bundleID[..<range.lowerBound])
            } else if let range = bundleID.range(of: ".widget", options: [.backwards, .caseInsensitive]) {
                baseID = String(bundleID[..<range.lowerBound])
            } else {
                baseID = bundleID
            }
            let derived = "group.\(baseID)"
            if !ids.contains(derived) {
                ids.append(derived)
            }
        }

        return ids
    }

    /// Reads `com.apple.security.application-groups` from `embedded.mobileprovision` if present,
    /// allowing automatic discovery when a sideloading tool rewrites App Group identifiers.
    private static func provisionedAppGroups() -> [String] {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let raw = try? Data(contentsOf: url),
              let start = raw.range(of: Data("<plist".utf8)),
              let end = raw.range(of: Data("</plist>".utf8), in: start.lowerBound..<raw.endIndex) else {
            return []
        }
        let plistData = raw.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String] else {
            return []
        }
        return groups
    }

    /// All App Group container URLs actually granted to this process.
    private static var resolvedContainers: [(id: String, url: URL)] {
        candidateGroupIdentifiers.compactMap { id in
            guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) else {
                return nil
            }
            return (id, url)
        }
    }

    /// Primary container URL (non-nil only when an App Group entitlement is granted to this process).
    static var containerURL: URL? {
        resolvedContainers.first?.url
    }

    static func save(_ snapshot: WidgetSnapshot) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else {
            log.error("Failed to encode WidgetSnapshot")
            return
        }

        // Channel 1: App Group Shared Container JSON File
        var wroteContainer = false
        for (groupID, dir) in resolvedContainers {
            do {
                try data.write(to: dir.appendingPathComponent(fileName), options: .atomic)
                try? FileManager.default.removeItem(at: dir.appendingPathComponent(emptyFileName))
                wroteContainer = true
            } catch {
                log.error("Container write failed for \(groupID, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        if !wroteContainer {
            log.error("No App Group container available for \(primaryGroupIdentifier, privacy: .public)")
        }

        // Channel 2: App Group UserDefaults
        for groupID in candidateGroupIdentifiers {
            if let defaults = UserDefaults(suiteName: groupID) {
                defaults.set(data, forKey: snapshotKey)
                defaults.set(false, forKey: emptyKey)
                defaults.synchronize()
            }
        }

        // Channel 3: Shared Keychain fallback
        writeToSharedKeychain(data)

        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Marks the active profile as having no weigh-ins and removes any stale snapshot.
    static func clear() {
        for (_, dir) in resolvedContainers {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(fileName))
            try? Data("empty".utf8).write(to: dir.appendingPathComponent(emptyFileName), options: .atomic)
        }
        for groupID in candidateGroupIdentifiers {
            if let defaults = UserDefaults(suiteName: groupID) {
                defaults.removeObject(forKey: snapshotKey)
                defaults.set(true, forKey: emptyKey)
                defaults.synchronize()
            }
        }
        deleteFromSharedKeychain()

        WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func loadResult() -> WidgetLoadResult {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let containers = resolvedContainers

        var snapshots: [WidgetSnapshot] = []
        var sawData = false

        // Channel 1: App Group Shared Container JSON File
        for (_, dir) in containers {
            if let data = try? Data(contentsOf: dir.appendingPathComponent(fileName)) {
                sawData = true
                if let decoded = try? decoder.decode(WidgetSnapshot.self, from: data) {
                    snapshots.append(decoded)
                }
            }
        }

        // Channel 2: App Group UserDefaults
        for groupID in candidateGroupIdentifiers {
            if let data = UserDefaults(suiteName: groupID)?.data(forKey: snapshotKey) {
                sawData = true
                if let decoded = try? decoder.decode(WidgetSnapshot.self, from: data) {
                    snapshots.append(decoded)
                }
            }
        }

        // Channel 3: Shared Keychain fallback
        if let keychainData = readFromSharedKeychain() {
            sawData = true
            if let decoded = try? decoder.decode(WidgetSnapshot.self, from: keychainData) {
                snapshots.append(decoded)
            }
        }

        if let latest = snapshots.max(by: { $0.updatedAt < $1.updatedAt }) {
            return .loaded(latest)
        }
        if sawData { return .decodeFailed }

        guard !containers.isEmpty else { return .containerUnavailable }

        let hasEmptyMarker = containers.contains { _, dir in
            FileManager.default.fileExists(atPath: dir.appendingPathComponent(emptyFileName).path)
        }
        let hasEmptyDefault = candidateGroupIdentifiers.contains { groupID in
            UserDefaults(suiteName: groupID)?.bool(forKey: emptyKey) == true
        }
        if hasEmptyMarker || hasEmptyDefault {
            return .noWeighIns
        }
        return .notSyncedYet
    }

    static func load() -> WidgetSnapshot? { loadResult().snapshot }

    // MARK: - Shared Keychain Helpers

    private static func writeToSharedKeychain(_ data: Data) {
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        let status = SecItemUpdate(baseQuery as CFDictionary, attributesToUpdate as CFDictionary)
        if status == errSecItemNotFound {
            var addQuery = baseQuery
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            _ = SecItemAdd(addQuery as CFDictionary, nil)
        }
    }

    private static func readFromSharedKeychain() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            return nil
        }
        return data
    }

    private static func deleteFromSharedKeychain() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        _ = SecItemDelete(query as CFDictionary)
    }
}