import Foundation
import SwiftData

/// Individual weight measurement stored in SwiftData.
/// All properties are optional or defaulted and avoid unique constraints
/// so CloudKit private-database sync can be enabled cleanly in Phase 2.
@Model
final class WeightEntry {
    var id: UUID = UUID()
    var weightKg: Double = 0.0
    var date: Date = Date()
    var note: String = ""
    var appleHealthId: String? = nil
    var source: String = "manual"
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    var profile: UserProfile? = nil

    init(
        id: UUID = UUID(),
        weightKg: Double,
        date: Date = Date(),
        note: String = "",
        appleHealthId: String? = nil,
        source: String = "manual",
        profile: UserProfile? = nil
    ) {
        self.id = id
        self.weightKg = weightKg
        self.date = date
        self.note = note
        self.appleHealthId = appleHealthId
        self.source = source
        self.createdAt = Date()
        self.updatedAt = Date()
        self.profile = profile
    }
}
