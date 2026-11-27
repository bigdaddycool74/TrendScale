import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    @Query(sort: \UserProfile.createdAt, order: .forward)
    private var profiles: [UserProfile]

    @State private var selectedTab: AppTab = .summary
    @State private var showingLogWeightSheet: Bool = false
    @State private var openProfilesManagerTrigger: Bool = false
    @State private var lockManager = BiometricLockManager()
    @State private var didCheckInitialLock: Bool = false

    enum AppTab: Int, Hashable {
        case summary = 0
        case charts = 1
        case logbook = 2
        case settings = 3
    }

    private var activeProfile: UserProfile? {
        profiles.first(where: \.isActive) ?? profiles.first
    }

    var body: some View {
        ZStack {
            AmoledPalette.background.ignoresSafeArea()

            if let profile = activeProfile {
                let summary = TrendEngine.analyze(profile: profile)
                let accent = profile.accentTheme.primaryColor

                TabView(selection: $selectedTab) {
                    SummaryView(
                        profile: profile,
                        allProfiles: profiles,
                        summary: summary,
                        onSwitchProfile: { chosen in
                            switchActiveProfile(to: chosen)
                        },
                        onViewAllProfiles: {
                            selectedTab = .settings
                            openProfilesManagerTrigger = true
                        },
                        onLogWeightTap: { showingLogWeightSheet = true }
                    )
                    .tabItem {
                        Label("Summary", systemImage: "square.grid.2x2.fill")
                    }
                    .tag(AppTab.summary)

                    ChartsView(
                        profile: profile,
                        summary: summary,
                        onLogWeightTap: { showingLogWeightSheet = true }
                    )
                    .tabItem {
                        Label("Charts", systemImage: "chart.xyaxis.line")
                    }
                    .tag(AppTab.charts)

                    LogbookView(
                        profile: profile,
                        summary: summary,
                        onLogWeightTap: { showingLogWeightSheet = true }
                    )
                    .tabItem {
                        Label("Logbook", systemImage: "list.bullet.rectangle.portrait")
                    }
                    .tag(AppTab.logbook)

                    SettingsView(
                        activeProfile: profile,
                        allProfiles: profiles,
                        summary: summary,
                        lockManager: lockManager,
                        openProfilesManager: $openProfilesManagerTrigger,
                        onSwitchProfile: { chosen in
                            switchActiveProfile(to: chosen)
                        }
                    )
                    .tabItem {
                        Label("Settings", systemImage: "slider.horizontal.3")
                    }
                    .tag(AppTab.settings)
                }
                .tint(accent)
                .sheet(isPresented: $showingLogWeightSheet) {
                    LogWeightSheet(
                        profile: profile,
                        editingEntry: nil,
                        suggestedWeightKg: summary.latestRawWeightKg ?? profile.startWeightKg ?? 80.0
                    )
                }

                if lockManager.isLocked {
                    LockScreenOverlay(lockManager: lockManager, accent: accent)
                        .transition(.opacity)
                }
            } else {
                ProgressView("Initializing TrendScale...")
                    .tint(.white)
                    .foregroundStyle(AmoledPalette.secondaryText)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            ensureDefaultProfileExists()
            if !didCheckInitialLock {
                didCheckInitialLock = true
                if let profile = activeProfile {
                    lockManager.lockIfEnabled(profile.useFaceIDLock)
                }
            }
            if let profile = activeProfile {
                WidgetSnapshotSync.publish(for: profile)
                Task {
                    await HealthKitManager.shared.startObservingBodyMass(for: profile, context: modelContext)
                }
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard let profile = activeProfile else { return }
            if newPhase == .background {
                lockManager.lockIfEnabled(profile.useFaceIDLock)
                WidgetSnapshotSync.publish(for: profile)
            } else if newPhase == .active {
                WidgetSnapshotSync.publish(for: profile)
                Task {
                    await HealthKitManager.shared.startObservingBodyMass(for: profile, context: modelContext)
                }
            }
        }
    }

    private func switchActiveProfile(to chosen: UserProfile) {
        for p in profiles {
            p.isActive = (p.id == chosen.id)
        }
        try? modelContext.save()
        WidgetSnapshotSync.publish(for: chosen)
        Task {
            await HealthKitManager.shared.startObservingBodyMass(for: chosen, context: modelContext)
        }
    }

    private func ensureDefaultProfileExists() {
        guard profiles.isEmpty else { return }
        let defaultProfile = UserProfile(
            name: "Primary",
            isActive: true,
            heightCm: 178.0,
            goalWeightKg: 78.0,
            milestoneCount: 10,
            smoothingMethod: .hybrid,
            weightUnit: .kg,
            bmiStandard: .who,
            accentTheme: .sapphire
        )
        modelContext.insert(defaultProfile)
        try? modelContext.save()
    }
}

#if DEBUG
#Preview {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(for: UserProfile.self, WeightEntry.self, configurations: config)
    let profile = UserProfile(name: "Primary", goalWeightKg: 78.0)
    container.mainContext.insert(profile)
    SampleDataSeeder.seedSampleEntries(for: profile, context: container.mainContext)
    return ContentView()
        .modelContainer(container)
}
#endif
