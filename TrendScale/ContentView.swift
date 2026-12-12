import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    @Query(sort: \UserProfile.createdAt, order: .forward)
    private var profiles: [UserProfile]

    /// Direct @Query on WeightEntry ensures SwiftUI always re-renders immediately on every
    /// insert, edit, delete, HealthKit merge, or CloudKit sync — and enables orphan rescue.
    @Query(sort: \WeightEntry.date, order: .forward)
    private var allWeightEntries: [WeightEntry]

    @State private var selectedTab: AppTab = .summary
    @State private var showingLogWeightSheet: Bool = false
    @State private var openProfilesManagerTrigger: Bool = false
    @State private var lockManager = BiometricLockManager()
    @State private var notificationManager = NotificationManager.shared
    @State private var didCheckInitialLock: Bool = false

    enum AppTab: Int, Hashable {
        case summary = 0
        case charts = 1
        case logbook = 2
        case settings = 3
    }

    private var activeProfile: UserProfile? {
        // Prefer an active profile that actually holds entries if duplicate active profiles exist
        let activeCandidates = profiles.filter(\.isActive)
        if let populatedActive = activeCandidates.max(by: { ($0.entries?.count ?? 0) < ($1.entries?.count ?? 0) }) {
            return populatedActive
        }
        return profiles.max(by: { ($0.entries?.count ?? 0) < ($1.entries?.count ?? 0) }) ?? profiles.first
    }

    /// Resolves entries for the active profile directly from the live `@Query` array so
    /// relationship faulting delays or CloudKit async merges never hide saved weigh-ins.
    private func liveEntries(for profile: UserProfile) -> [WeightEntry] {
        let matched = allWeightEntries.filter { $0.profile?.id == profile.id || (profiles.count == 1 && $0.profile == nil) }
        if !matched.isEmpty {
            return matched
        }
        return profile.sortedEntriesAscending
    }

    var body: some View {
        ZStack {
            AmoledPalette.background.ignoresSafeArea()

            if let profile = activeProfile {
                let entriesForActive = liveEntries(for: profile)
                let summary = TrendEngine.analyze(profile: profile, explicitEntries: entriesForActive)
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
                        entries: entriesForActive.sorted { $0.date > $1.date },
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
                    .tint(AmoledPalette.primaryText)
                    .foregroundStyle(AmoledPalette.secondaryText)
            }
        }
        .onAppear {
            reconcileProfilesAndEntries()
            HealthKitManager.shared.ensureLinkedProfileMigrated(profiles: profiles)
            if !didCheckInitialLock {
                didCheckInitialLock = true
                if let profile = activeProfile {
                    lockManager.lockIfEnabled(profile.useFaceIDLock)
                }
            }
            if let profile = activeProfile {
                WidgetSnapshotSync.publish(for: profile)
            }
            startHealthKitObserverIfLinked()
            if notificationManager.shouldOpenLogWeightSheet {
                notificationManager.shouldOpenLogWeightSheet = false
                showingLogWeightSheet = true
            }
        }
        .onChange(of: notificationManager.shouldOpenLogWeightSheet) { _, shouldOpen in
            if shouldOpen {
                notificationManager.shouldOpenLogWeightSheet = false
                showingLogWeightSheet = true
            }
        }
        .onChange(of: allWeightEntries.count) { _, _ in
            reconcileOrphanedEntries()
            if let profile = activeProfile {
                WidgetSnapshotSync.publish(for: profile)
            }
        }
        .onChange(of: profiles.count) { _, _ in
            reconcileProfilesAndEntries()
            HealthKitManager.shared.ensureLinkedProfileMigrated(profiles: profiles)
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard let profile = activeProfile else { return }
            if newPhase == .background {
                lockManager.lockIfEnabled(profile.useFaceIDLock)
                WidgetSnapshotSync.publish(for: profile)
            } else if newPhase == .active {
                reconcileProfilesAndEntries()
                HealthKitManager.shared.ensureLinkedProfileMigrated(profiles: profiles)
                WidgetSnapshotSync.publish(for: profile)
                startHealthKitObserverIfLinked()
            }
        }
    }

    /// Starts HealthKit observation ONLY for the single profile explicitly linked to Apple Health.
    private func startHealthKitObserverIfLinked() {
        guard let linkedProfile = profiles.first(where: { HealthKitManager.shared.isLinked(to: $0) }) else {
            return
        }
        Task {
            await HealthKitManager.shared.startObservingBodyMass(for: linkedProfile, context: modelContext)
        }
    }

    private func switchActiveProfile(to chosen: UserProfile) {
        for p in profiles {
            p.isActive = (p.id == chosen.id)
        }
        try? modelContext.save()
        WidgetSnapshotSync.publish(for: chosen)
        // Only observe HealthKit for the single Health-linked profile (never auto-sync into secondary profiles)
        startHealthKitObserverIfLinked()
    }

    /// Prevents CloudKit duplicate empty "Primary" profiles and rescues any orphaned WeightEntry rows.
    private func reconcileProfilesAndEntries() {
        if profiles.isEmpty {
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
            return
        }

        // Remove accidental empty duplicate "Primary" profiles created during CloudKit sync races
        let primaryProfiles = profiles.filter { $0.name == "Primary" }
        if primaryProfiles.count > 1 {
            let keeper = primaryProfiles.max { pA, pB in
                let countA = allWeightEntries.filter { $0.profile?.id == pA.id }.count
                let countB = allWeightEntries.filter { $0.profile?.id == pB.id }.count
                return countA < countB
            } ?? primaryProfiles[0]

            var didMutate = false
            for dup in primaryProfiles where dup.id != keeper.id {
                let dupEntries = allWeightEntries.filter { $0.profile?.id == dup.id }
                if dupEntries.isEmpty && (dup.entries ?? []).isEmpty {
                    modelContext.delete(dup)
                    didMutate = true
                }
            }
            if !keeper.isActive {
                keeper.isActive = true
                didMutate = true
            }
            if didMutate {
                try? modelContext.save()
            }
        }

        // Ensure exactly one profile is marked active
        let activeList = profiles.filter(\.isActive)
        if activeList.count != 1, let chosen = activeProfile {
            for p in profiles {
                p.isActive = (p.id == chosen.id)
            }
            try? modelContext.save()
        }

        reconcileOrphanedEntries()
    }

    /// Re-attaches any WeightEntry whose `profile` relationship became nil during CloudKit sync
    /// to the original primary profile (never to a newly created secondary profile).
    private func reconcileOrphanedEntries() {
        guard let target = profiles.min(by: { $0.createdAt < $1.createdAt }) ?? activeProfile else { return }
        let orphans = allWeightEntries.filter { $0.profile == nil }
        guard !orphans.isEmpty else { return }

        var currentEntries = target.entries ?? []
        var existingIds = Set(currentEntries.map(\.id))

        for entry in orphans {
            entry.profile = target
            if !existingIds.contains(entry.id) {
                currentEntries.append(entry)
                existingIds.insert(entry.id)
            }
        }
        target.entries = currentEntries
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
