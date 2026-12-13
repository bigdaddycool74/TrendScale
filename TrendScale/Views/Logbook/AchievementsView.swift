import SwiftUI
import SwiftData

/// Dedicated AMOLED Achievements & Badges modal sheet displaying dynamically evaluated
/// Weight Loss Milestones, Consistency Streaks, and Trend & Goal Badges.
struct AchievementsView: View {
    @Environment(\.dismiss) private var dismiss

    let achievementSummary: AchievementSummary
    let accent: Color

    private let gridColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    heroHeaderCard

                    ForEach(AchievementCategory.allCases) { category in
                        let categoryBadges = achievementSummary.badges.filter { $0.category == category }
                        if !categoryBadges.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text(category.rawValue.uppercased())
                                        .font(.caption2.weight(.bold))
                                        .tracking(1.0)
                                        .foregroundStyle(AmoledPalette.secondaryText)
                                    Spacer()
                                    let done = categoryBadges.filter(\.isUnlocked).count
                                    Text("\(done)/\(categoryBadges.count)")
                                        .font(.caption2.weight(.bold).monospacedDigit())
                                        .foregroundStyle(accent)
                                }
                                .padding(.horizontal, 2)

                                LazyVGrid(columns: gridColumns, spacing: 10) {
                                    ForEach(categoryBadges) { badge in
                                        badgeCard(badge)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .background(AmoledPalette.background.ignoresSafeArea())
            .navigationTitle("Achievements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.bold)
                        .foregroundStyle(accent)
                }
            }
        }
    }

    private var heroHeaderCard: some View {
        let ratio = achievementSummary.totalCount > 0
            ? Double(achievementSummary.unlockedCount) / Double(achievementSummary.totalCount)
            : 0.0

        return VStack(spacing: 12) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [AmoledPalette.warningAmber.opacity(0.35), AmoledPalette.warningAmber.opacity(0.05)],
                                center: .center,
                                startRadius: 6,
                                endRadius: 34
                            )
                        )
                        .frame(width: 60, height: 60)

                    Image(systemName: "trophy.fill")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color(hex: 0xFDE047), Color(hex: 0xF59E0B)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("\(achievementSummary.unlockedCount) of \(achievementSummary.totalCount) Badges")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(AmoledPalette.primaryText)
                    Text("\(Int((ratio * 100).rounded()))% unlocked across your journey")
                        .font(.caption)
                        .foregroundStyle(AmoledPalette.secondaryText)
                }

                Spacer()
            }

            // Progress track
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(AmoledPalette.subtleFill)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [accent, AmoledPalette.warningAmber],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(6, geo.size.width * CGFloat(ratio)))
                }
            }
            .frame(height: 7)

            HStack(spacing: 10) {
                streakChip(label: "Current Streak", value: "\(achievementSummary.currentStreakDays)d", color: accent)
                streakChip(label: "Best Streak", value: "\(achievementSummary.longestStreakDays)d", color: AmoledPalette.warningAmber)
                streakChip(label: "Total Logs", value: "\(achievementSummary.totalEntries)", color: AmoledPalette.positiveGreen)
            }
        }
        .amoledCard(padding: 16, cornerRadius: 20)
    }

    private func streakChip(label: String, value: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(AmoledPalette.mutedText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func badgeCard(_ badge: AchievementBadge) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                ZStack {
                    if badge.isUnlocked {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [badge.tintColor.opacity(0.38), badge.tintColor.opacity(0.10)],
                                    center: .center,
                                    startRadius: 2,
                                    endRadius: 24
                                )
                            )
                            .frame(width: 42, height: 42)
                            .shadow(color: badge.tintColor.opacity(0.45), radius: 6)

                        Image(systemName: badge.icon)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(badge.tintColor)
                    } else {
                        Circle()
                            .fill(AmoledPalette.subtleFill)
                            .frame(width: 42, height: 42)

                        Image(systemName: badge.icon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(AmoledPalette.mutedText)
                    }
                }

                Spacer()

                if badge.isUnlocked {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.caption)
                        .foregroundStyle(badge.tintColor)
                } else {
                    Image(systemName: "lock.fill")
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.mutedText)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(badge.title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(badge.isUnlocked ? AmoledPalette.primaryText : AmoledPalette.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                if badge.isUnlocked {
                    if let d = badge.unlockedDate {
                        Text("Unlocked \(d.formatted(.dateTime.month(.abbreviated).day().year()))")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(badge.tintColor)
                    } else {
                        Text("Unlocked")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(badge.tintColor)
                    }
                } else {
                    Text(badge.lockedProgressText)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(AmoledPalette.mutedText)
                        .lineLimit(2)
                }
            }

            if !badge.isUnlocked {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(AmoledPalette.subtleFill)
                        Capsule()
                            .fill(badge.tintColor.opacity(0.55))
                            .frame(width: max(0, geo.size.width * CGFloat(badge.progress)))
                    }
                }
                .frame(height: 4)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 126, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(badge.isUnlocked ? AmoledPalette.cardSurface : AmoledPalette.cardSurface.opacity(0.65))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(
                            badge.isUnlocked ? badge.tintColor.opacity(0.42) : AmoledPalette.hairline,
                            lineWidth: 1
                        )
                )
        )
    }
}

#if DEBUG
#Preview {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(for: UserProfile.self, WeightEntry.self, configurations: config)
    let profile = UserProfile(name: "Fadi", goalWeightKg: 78.0)
    container.mainContext.insert(profile)
    SampleDataSeeder.seedSampleEntries(for: profile, context: container.mainContext)
    let summary = TrendEngine.analyze(profile: profile)
    let ach = AchievementEngine.evaluate(profile: profile, summary: summary, entries: profile.sortedEntriesAscending)
    return AchievementsView(achievementSummary: ach, accent: profile.accentTheme.primaryColor)
        .modelContainer(container)
}
#endif
