import Foundation

/// Main-app helper that converts a `UserProfile` + `TrendSummary` into a `WidgetSnapshot`
/// and pushes it through `WidgetDataBridge` to update Home Screen & Lock Screen widgets.
enum WidgetSnapshotSync {
    static func publish(for profile: UserProfile, summary: TrendSummary? = nil) {
        let computed = summary ?? TrendEngine.analyze(profile: profile)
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
