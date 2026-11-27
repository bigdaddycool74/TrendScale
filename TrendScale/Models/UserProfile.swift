import Foundation
import SwiftData

/// User profile & preferences stored in SwiftData.
/// Uses CloudKit-compatible defaults, primitive raw values for enums, and optional relationships.
@Model
final class UserProfile {
    var id: UUID = UUID()
    var name: String = "Primary"
    var isActive: Bool = true
    var createdAt: Date = Date()

    // Anthropometrics & Goal Configuration
    var heightCm: Double = 175.0
    var startWeightKg: Double? = nil
    var startDate: Date? = nil
    var goalWeightKg: Double = 75.0

    // Milestones Configuration
    var milestoneModeRaw: String = MilestoneMode.equalCount.rawValue
    var milestoneCount: Int = 10
    var milestoneFixedStepKg: Double = 2.0

    // Analytics & Preferences
    var smoothingMethodRaw: String = SmoothingMethod.hybrid.rawValue
    var weightUnitRaw: String = WeightUnit.kg.rawValue
    var bmiStandardRaw: String = BMIStandard.who.rawValue
    var accentThemeRaw: String = AccentTheme.sapphire.rawValue

    // Deluxe Commitment Mode
    var commitmentTargetDate: Date? = nil

    // Security
    var useFaceIDLock: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \WeightEntry.profile)
    var entries: [WeightEntry]? = []

    init(
        id: UUID = UUID(),
        name: String = "Primary",
        isActive: Bool = true,
        heightCm: Double = 175.0,
        startWeightKg: Double? = nil,
        startDate: Date? = nil,
        goalWeightKg: Double = 75.0,
        milestoneMode: MilestoneMode = .equalCount,
        milestoneCount: Int = 10,
        milestoneFixedStepKg: Double = 2.0,
        smoothingMethod: SmoothingMethod = .hybrid,
        weightUnit: WeightUnit = .kg,
        bmiStandard: BMIStandard = .who,
        accentTheme: AccentTheme = .sapphire,
        commitmentTargetDate: Date? = nil,
        useFaceIDLock: Bool = false
    ) {
        self.id = id
        self.name = name
        self.isActive = isActive
        self.createdAt = Date()
        self.heightCm = heightCm
        self.startWeightKg = startWeightKg
        self.startDate = startDate
        self.goalWeightKg = goalWeightKg
        self.milestoneModeRaw = milestoneMode.rawValue
        self.milestoneCount = milestoneCount
        self.milestoneFixedStepKg = milestoneFixedStepKg
        self.smoothingMethodRaw = smoothingMethod.rawValue
        self.weightUnitRaw = weightUnit.rawValue
        self.bmiStandardRaw = bmiStandard.rawValue
        self.accentThemeRaw = accentTheme.rawValue
        self.commitmentTargetDate = commitmentTargetDate
        self.useFaceIDLock = useFaceIDLock
        self.entries = []
    }

    // MARK: - Typed Enum Wrappers

    var weightUnit: WeightUnit {
        get { WeightUnit(rawValue: weightUnitRaw) ?? .kg }
        set { weightUnitRaw = newValue.rawValue }
    }

    var smoothingMethod: SmoothingMethod {
        get { SmoothingMethod(rawValue: smoothingMethodRaw) ?? .hybrid }
        set { smoothingMethodRaw = newValue.rawValue }
    }

    var milestoneMode: MilestoneMode {
        get { MilestoneMode(rawValue: milestoneModeRaw) ?? .equalCount }
        set { milestoneModeRaw = newValue.rawValue }
    }

    var bmiStandard: BMIStandard {
        get { BMIStandard(rawValue: bmiStandardRaw) ?? .who }
        set { bmiStandardRaw = newValue.rawValue }
    }

    var accentTheme: AccentTheme {
        get { AccentTheme(rawValue: accentThemeRaw) ?? .sapphire }
        set { accentThemeRaw = newValue.rawValue }
    }

    var sortedEntriesAscending: [WeightEntry] {
        (entries ?? []).sorted { $0.date < $1.date }
    }

    var sortedEntriesDescending: [WeightEntry] {
        (entries ?? []).sorted { $0.date > $1.date }
    }
}
