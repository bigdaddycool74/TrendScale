import SwiftUI
import SwiftData

struct SummaryView: View {
    @Environment(\.modelContext) private var modelContext

    let profile: UserProfile
    let allProfiles: [UserProfile]
    let summary: TrendSummary
    let onSwitchProfile: (UserProfile) -> Void
    let onViewAllProfiles: () -> Void
    let onLogWeightTap: () -> Void

    private var unit: WeightUnit { profile.weightUnit }
    private var accent: Color { profile.accentTheme.primaryColor }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if summary.allPoints.isEmpty {
                        emptyStateCard
                    }

                    // 1. Moving Average Trend Hero Card (with 10-Day Sparkline)
                    HeroTrendCard(
                        summary: summary,
                        unit: unit,
                        smoothingMethod: profile.smoothingMethod,
                        accent: accent
                    )

                    // 2. Radial Milestone Progress Card
                    MilestonesCard(
                        summary: summary,
                        unit: unit,
                        accent: accent
                    )

                    // 3. Weight Trends (Compact 4-Tile Strip)
                    WeeklyRateCard(
                        summary: summary,
                        unit: unit,
                        accent: accent
                    )

                    // 4. Predictions Card (ETAs / Date Sim / Commit)
                    PredictionsCard(
                        profile: profile,
                        summary: summary,
                        unit: unit,
                        accent: accent
                    )
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 90)
            }
            .background(AmoledPalette.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    profileSwitcherMenu
                }

                ToolbarItem(placement: .principal) {
                    Text("\(profile.name)'s Summary")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(AmoledPalette.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onLogWeightTap) {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(accent)
                            .frame(width: 38, height: 38)
                            .background(
                                Circle()
                                    .fill(accent.opacity(0.20))
                                    .overlay(
                                        Circle()
                                            .strokeBorder(accent.opacity(0.55), lineWidth: 1.25)
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Log Weight")
                }
            }
        }
    }

    // MARK: - Un-truncated Top-Left Profile Switcher Pill & Menu

    private var profileSwitcherMenu: some View {
        Menu {
            ForEach(allProfiles) { item in
                Button {
                    onSwitchProfile(item)
                } label: {
                    Text(item.name)
                    Text(profileMenuSubtitle(for: item))
                    if item.id == profile.id {
                        Image(systemName: "checkmark")
                    }
                }
            }

            Divider()

            Button {
                onViewAllProfiles()
            } label: {
                Label("View All Profiles...", systemImage: "person.2.fill")
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(accent)

                Text(profile.name)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AmoledPalette.primaryText)
                    .lineLimit(1)

                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(AmoledPalette.secondaryText)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(AmoledPalette.elevatedSurface)
                    .overlay(
                        Capsule()
                            .strokeBorder(accent.opacity(0.38), lineWidth: 1)
                    )
            )
            .fixedSize()
        }
    }

    private func profileMenuSubtitle(for item: UserProfile) -> String {
        let sorted = item.sortedEntriesDescending
        let count = sorted.count
        let entryLabel = count == 1 ? "1 weight entry" : "\(count) weight entries"
        let healthTag = HealthKitManager.shared.isLinked(to: item) ? " • ♥ Health" : ""

        guard let latestDate = sorted.first?.date else {
            return "\(entryLabel) • No logs yet\(healthTag)"
        }

        let updatedText: String
        if Calendar.current.isDateInToday(latestDate) {
            updatedText = "Today"
        } else if Calendar.current.isDateInYesterday(latestDate) {
            updatedText = "Yesterday"
        } else {
            updatedText = latestDate.formatted(.dateTime.month(.abbreviated).day())
        }
        return "\(entryLabel) • Updated: \(updatedText)\(healthTag)"
    }

    private var emptyStateCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "scalemass.fill")
                .font(.system(size: 34))
                .foregroundStyle(accent)

            Text("Welcome to TrendScale")
                .font(.headline.weight(.bold))
                .foregroundStyle(AmoledPalette.primaryText)

            Text("Log your first weigh-in or load realistic sample data to explore smoothed trends, milestones, predictions, and BMI analytics.")
                .font(.caption)
                .foregroundStyle(AmoledPalette.secondaryText)
                .multilineTextAlignment(.center)

            HStack(spacing: 10) {
                Button(action: onLogWeightTap) {
                    Text("+ Log First Weight")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(accent, in: Capsule())
                }

                Button {
                    SampleDataSeeder.seedSampleEntries(for: profile, context: modelContext)
                    try? modelContext.save()
                    WidgetSnapshotSync.publish(for: profile)
                } label: {
                    Text("Load Sample Data")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(accent.opacity(0.14), in: Capsule())
                }
            }
        }
        .frame(maxWidth: .infinity)
        .amoledCard(padding: 20)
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
    return SummaryView(
        profile: profile,
        allProfiles: [profile],
        summary: summary,
        onSwitchProfile: { _ in },
        onViewAllProfiles: {},
        onLogWeightTap: {}
    )
    .modelContainer(container)
    .preferredColorScheme(.dark)
}
#endif
