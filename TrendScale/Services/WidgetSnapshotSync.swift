import Foundation
import SwiftData

/// Main-app helper that converts a `UserProfile` + `TrendSummary` into a `WidgetSnapshot`
/// and pushes it through `WidgetDataBridge` to update Home Screen & Lock Screen widgets.
enum WidgetSnapshotSync {
    /// Fetches entries for `profile` directly from its `ModelContext` when available so
    /// newly inserted, edited, or deleted weigh-ins are reflected immediately without
    /// waiting for SwiftData inverse-relationship faulting.
    private static func resolveEntries(for profile: UserProfile) -> [WeightEntry] {
        if let context = profile.modelContext,
           let all = try? context.fetch(FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.date)])) {
            let profileCount = (try? context.fetchCount(FetchDescriptor<UserProfile>())) ?? 1
            return all.filter {
                !$0.isDeleted && ($0.profile?.id == profile.id || ($0.profile == nil && profileCount == 1))
            }
        }
        return profile.sortedEntriesAscending
    }

    /// Queries the active profile straight from the context and publishes. Safe to call at launch.
    @MainActor
    static func updateSnapshot(context: ModelContext) {
        guard let profiles = try? context.fetch(FetchDescriptor<UserProfile>(sortBy: [SortDescriptor(\.createdAt)])),
              !profiles.isEmpty else {
            WidgetDataBridge.clear()
            return
        }
        let populated = { (p: UserProfile) in resolveEntries(for: p).count }
        let active = profiles.filter(\.isActive).max { populated($0) < populated($1) }
            ?? profiles.max { populated($0) < populated($1) }
            ?? profiles[0]
        publish(for: active)
    }

    static func publish(for profile: UserProfile, summary: TrendSummary? = nil) {
        let computed = summary ?? TrendEngine.analyze(profile: profile, explicitEntries: resolveEntries(for: profile))
        guard let smoothedKg = computed.currentTrendWeightKg,
              let rawKg = computed.latestRawWeightKg else {
            WidgetDataBridge.clear()
            return
        }

        // Convert canonical kg values into "kg" or "lbs" for the widget payload
        let widgetUnit: String = (profile.weightUnit == .kg) ? "kg" : "lbs"
        let factor: Double = (widgetUnit == "kg") ? 1.0 : WeightUnit.lbsPerKg

        let tenDayBestKg = computed.tenDayBestKg ?? rawKg
        let weeklyRateKg = computed.weeklyRate7dKg ?? computed.weeklyRate30dKg
        let activeMilestone = computed.nextMilestone
        let milestoneProgress: Double = {
            if let current = activeMilestone {
                return max(0.0, min(1.0, current.progress))
            }
            return computed.milestones.isEmpty ? 0.0 : 1.0
        }()

        let snapshot = WidgetSnapshot(
            smoothedWeight: smoothedKg * factor,
            rawWeight: rawKg * factor,
            tenDayBest: tenDayBestKg * factor,
            weeklyRate: weeklyRateKg.map { $0 * factor },
            unit: widgetUnit,
            nextMilestoneWeight: activeMilestone.map { $0.targetWeightKg * factor },
            milestoneProgress: milestoneProgress,
            finalGoalWeight: profile.goalWeightKg * factor,
            projectedGoalDate: computed.predictions?.finalGoalETA,
            accentColorHex: profile.accentTheme.hexString,
            milestoneIndex: activeMilestone?.index,
            milestoneTotal: computed.milestones.isEmpty ? nil : computed.milestones.count,
            profileName: profile.name,
            updatedAt: Date()
        )

        WidgetDataBridge.save(snapshot)
    }
}
