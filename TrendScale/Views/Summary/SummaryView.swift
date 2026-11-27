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
            ZStack(alignment: .bottomTrailing) {
                AmoledPalette.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        if summary.allPoints.isEmpty {
                            emptyStateCard
                        }

                        HeroTrendCard(
                            summary: summary,
                            unit: unit,
                            smoothingMethod: profile.smoothingMethod,
                            accent: accent
                        )

                        WeeklyRateCard(
                            summary: summary,
                            unit: unit,
                            accent: accent
                        )

                        MilestonesCard(
                            summary: summary,
                            unit: unit,
                            accent: accent
                        )

                        PredictionsCard(
                            profile: profile,
                            summary: summary,
                            unit: unit,
                            accent: accent
                        )

                        BMICard(
                            profile: profile,
                            summary: summary,
                            unit: unit,
                            accent: accent
                        )
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 96)
                }

                // Floating Quick "+ Log Weight" pill button
                Button(action: onLogWeightTap) {
                    HStack(spacing: 8) {
                        Image(systemName: "plus")
                            .font(.subheadline.weight(.bold))
                        Text("Log Weight")
                            .font(.subheadline.weight(.bold))
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
                    .background(accent, in: Capsule())
                    .shadow(color: accent.opacity(0.45), radius: 12, x: 0, y: 6)
                }
                .padding(.trailing, 20)
                .padding(.bottom, 16)
            }
            .navigationTitle("\(profile.name)'s Summary")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    profileSwitcherMenu
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onLogWeightTap) {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(accent)
                    }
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
            HStack(spacing: 6) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accent)

                Text("Profiles")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(AmoledPalette.secondaryText)
            }
            .padding(.horizontal, 11)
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

        guard let latestDate = sorted.first?.date else {
            return "\(entryLabel) • No logs yet"
        }

        let updatedText: String
        if Calendar.current.isDateInToday(latestDate) {
            updatedText = "Today"
        } else if Calendar.current.isDateInYesterday(latestDate) {
            updatedText = "Yesterday"
        } else {
            updatedText = latestDate.formatted(.dateTime.month(.abbreviated).day())
        }
        return "\(entryLabel) • Updated: \(updatedText)"
    }

    private var emptyStateCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "scalemass.fill")
                .font(.system(size: 34))
                .foregroundStyle(accent)

            Text("Welcome to TrendScale")
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)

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
    let profile = UserProfile(name: "Alex", goalWeightKg: 78.0)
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
