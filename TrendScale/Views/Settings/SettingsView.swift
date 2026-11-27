import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext

    let activeProfile: UserProfile
    let allProfiles: [UserProfile]
    let lockManager: BiometricLockManager
    let onSwitchProfile: (UserProfile) -> Void

    @State private var healthKit = HealthKitManager.shared
    @State private var showingThemeSheet: Bool = false
    @State private var showingNewProfileAlert: Bool = false
    @State private var newProfileName: String = ""
    @State private var showingClearDataConfirm: Bool = false
    @State private var showingDeleteProfileConfirm: Bool = false
    @State private var widgetRefreshConfirmation: Bool = false

    @State private var goalWeightText: String = ""
    @State private var startWeightOverrideText: String = ""
    @State private var heightCmText: String = ""
    @State private var didSyncFields: Bool = false

    private var unit: WeightUnit { activeProfile.weightUnit }
    private var accent: Color { activeProfile.accentTheme.primaryColor }

    private var appVersionString: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.2"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "2"
        return "Version \(short) (Build \(build))"
    }

    private var themeBinding: Binding<AccentTheme> {
        Binding(
            get: { activeProfile.accentTheme },
            set: {
                activeProfile.accentTheme = $0
                WidgetSnapshotSync.publish(for: activeProfile)
            }
        )
    }

    private var unitBinding: Binding<WeightUnit> {
        Binding(
            get: { activeProfile.weightUnit },
            set: { newUnit in
                activeProfile.weightUnit = newUnit
                syncNumericFields()
                WidgetSnapshotSync.publish(for: activeProfile)
            }
        )
    }

    private var smoothingBinding: Binding<SmoothingMethod> {
        Binding(
            get: { activeProfile.smoothingMethod },
            set: {
                activeProfile.smoothingMethod = $0
                WidgetSnapshotSync.publish(for: activeProfile)
            }
        )
    }

    private var milestoneModeBinding: Binding<MilestoneMode> {
        Binding(
            get: { activeProfile.milestoneMode },
            set: {
                activeProfile.milestoneMode = $0
                WidgetSnapshotSync.publish(for: activeProfile)
            }
        )
    }

    private var faceIDBinding: Binding<Bool> {
        Binding(
            get: { activeProfile.useFaceIDLock },
            set: { activeProfile.useFaceIDLock = $0 }
        )
    }

    private var startOverEnabledBinding: Binding<Bool> {
        Binding(
            get: { activeProfile.startDate != nil },
            set: { enabled in
                activeProfile.startDate = enabled ? Calendar.current.startOfDay(for: Date()) : nil
                WidgetSnapshotSync.publish(for: activeProfile)
            }
        )
    }

    private var startOverDateBinding: Binding<Date> {
        Binding(
            get: { activeProfile.startDate ?? Date() },
            set: {
                activeProfile.startDate = $0
                WidgetSnapshotSync.publish(for: activeProfile)
            }
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AmoledPalette.background.ignoresSafeArea()

                Form {
                    syncAndIntegrationsSection
                    profilesSection
                    goalsAndBodySection
                    milestonesSection
                    smoothingSection
                    appearanceSection
                    unitsAndPrivacySection
                    dataToolsSection
                    aboutSection
                }
                .scrollContentBackground(.hidden)
                .tint(accent)
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.large)
            .onAppear {
                if !didSyncFields {
                    didSyncFields = true
                    syncNumericFields()
                }
            }
            .onChange(of: activeProfile.id) { _, _ in
                syncNumericFields()
            }
            .sheet(isPresented: $showingThemeSheet) {
                ThemePickerSheet(selectedTheme: themeBinding)
            }
            .alert("New Profile", isPresented: $showingNewProfileAlert) {
                TextField("Profile name (e.g. Bulk, Cut, Partner)", text: $newProfileName)
                Button("Create") { createNewProfile() }
                Button("Cancel", role: .cancel) { newProfileName = "" }
            } message: {
                Text("Each profile tracks its own weigh-ins, milestones, goals, units, and accent theme.")
            }
            .confirmationDialog("Clear All Entries?", isPresented: $showingClearDataConfirm, titleVisibility: .visible) {
                Button("Delete All Weigh-Ins for \(activeProfile.name)", role: .destructive) {
                    clearActiveProfileEntries()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently deletes all weigh-in records for the active profile.")
            }
            .confirmationDialog("Delete Profile?", isPresented: $showingDeleteProfileConfirm, titleVisibility: .visible) {
                Button("Delete \(activeProfile.name)", role: .destructive) {
                    deleteActiveProfile()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently removes this profile and all its weigh-ins.")
            }
        }
    }

    // MARK: - Sync & Integrations (HealthKit, CloudKit, WidgetKit)

    private var syncAndIntegrationsSection: some View {
        Section {
            // Apple Health (HealthKit) Status Card
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: "heart.fill")
                        .font(.title3)
                        .foregroundStyle(.pink)
                        .frame(width: 32, height: 32)
                        .background(Color.pink.opacity(0.15), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Apple Health Sync")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)

                        if !healthKit.isHealthDataAvailable {
                            Text("Unavailable on this device")
                                .font(.caption2)
                                .foregroundStyle(AmoledPalette.mutedText)
                        } else if healthKit.isConnected {
                            if let lastSync = healthKit.lastSyncDate {
                                Text("Connected • Last synced \(lastSync.formatted(.relative(presentation: .named)))")
                                    .font(.caption2)
                                    .foregroundStyle(AmoledPalette.positiveGreen)
                            } else {
                                Text("Connected • Two-way sync active")
                                    .font(.caption2)
                                    .foregroundStyle(AmoledPalette.positiveGreen)
                            }
                        } else {
                            Text("Full history import + live smart-scale sync")
                                .font(.caption2)
                                .foregroundStyle(AmoledPalette.secondaryText)
                        }
                    }

                    Spacer()

                    if healthKit.isSyncing {
                        ProgressView()
                            .tint(accent)
                    } else if healthKit.isConnected {
                        Text("Active")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AmoledPalette.positiveGreen)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(AmoledPalette.positiveGreen.opacity(0.15), in: Capsule())
                    }
                }

                if !healthKit.lastSyncSummary.isEmpty {
                    Text(healthKit.lastSyncSummary)
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.secondaryText)
                }

                if let err = healthKit.errorMessage {
                    Text(err)
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.negativeRed)
                }

                Button {
                    Task {
                        await healthKit.syncNow(for: activeProfile, context: modelContext)
                        syncNumericFields()
                    }
                } label: {
                    HStack {
                        Image(systemName: "arrow.triangle.2.circlepath")
                        Text(healthKit.isConnected ? "Sync Apple Health Now" : "Connect & Sync Apple Health Now")
                            .fontWeight(.semibold)
                    }
                    .font(.caption)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .foregroundStyle(accent)
                }
                .buttonStyle(.plain)
                .disabled(healthKit.isSyncing || !healthKit.isHealthDataAvailable)
            }
            .padding(.vertical, 4)
            .listRowBackground(AmoledPalette.cardSurface)

            // iCloud Sync Status Row
            HStack(spacing: 12) {
                Image(systemName: "icloud.fill")
                    .foregroundStyle(.cyan)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text(TrendScaleApp.isCloudKitActive ? "iCloud Sync: Active" : "iCloud Sync: Local Fallback")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Text("iCloud.com.bigdaddycool74.TrendScale")
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.secondaryText)
                }

                Spacer()

                Circle()
                    .fill(TrendScaleApp.isCloudKitActive ? AmoledPalette.positiveGreen : AmoledPalette.warningAmber)
                    .frame(width: 9, height: 9)
            }
            .listRowBackground(AmoledPalette.cardSurface)

            // Home & Lock Screen Widgets Row
            Button {
                WidgetSnapshotSync.publish(for: activeProfile)
                widgetRefreshConfirmation = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    widgetRefreshConfirmation = false
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "square.grid.2x2.fill")
                        .foregroundStyle(accent)
                        .frame(width: 24)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Home & Lock Screen Widgets")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                        Text(widgetRefreshConfirmation ? "Widget timelines reloaded!" : "App Group: group.com.bigdaddycool74.TrendScale")
                            .font(.caption2)
                            .foregroundStyle(widgetRefreshConfirmation ? AmoledPalette.positiveGreen : AmoledPalette.secondaryText)
                    }

                    Spacer()

                    Text("Refresh")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(accent.opacity(0.14), in: Capsule())
                }
            }
            .listRowBackground(AmoledPalette.cardSurface)
        } header: {
            Text("Apple Health, iCloud & Widgets")
        }
    }

    // MARK: - Profiles Section

    private var profilesSection: some View {
        Section {
            ForEach(allProfiles) { profile in
                Button {
                    onSwitchProfile(profile)
                } label: {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(profile.accentTheme.primaryColor)
                            .frame(width: 12, height: 12)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(profile.name)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.white)
                            Text("\((profile.entries ?? []).count) entries • Goal \(profile.weightUnit.format(profile.goalWeightKg))")
                                .font(.caption2)
                                .foregroundStyle(AmoledPalette.secondaryText)
                        }

                        Spacer()

                        if profile.id == activeProfile.id {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(accent)
                        }
                    }
                }
                .listRowBackground(AmoledPalette.cardSurface)
            }

            Button {
                newProfileName = ""
                showingNewProfileAlert = true
            } label: {
                Label("Add Profile", systemImage: "person.badge.plus")
                    .foregroundStyle(accent)
            }
            .listRowBackground(AmoledPalette.cardSurface)

            if allProfiles.count > 1 {
                Button(role: .destructive) {
                    showingDeleteProfileConfirm = true
                } label: {
                    Label("Delete Active Profile", systemImage: "person.crop.circle.badge.minus")
                }
                .listRowBackground(AmoledPalette.cardSurface)
            }
        } header: {
            Text("Profiles")
        }
    }

    // MARK: - Goals & Body

    private var goalsAndBodySection: some View {
        Section {
            HStack {
                Text("Height (cm)")
                Spacer()
                TextField("175", text: $heightCmText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 90)
                    .onSubmit { commitHeight() }
                    .onChange(of: heightCmText) { _, _ in commitHeight() }
                Text("cm")
                    .foregroundStyle(AmoledPalette.secondaryText)
            }
            .listRowBackground(AmoledPalette.cardSurface)

            HStack {
                Text("Final Goal Weight")
                Spacer()
                TextField("75.0", text: $goalWeightText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 90)
                    .onSubmit { commitGoalWeight() }
                    .onChange(of: goalWeightText) { _, _ in commitGoalWeight() }
                Text(unit == .st ? "lbs" : unit.symbol)
                    .foregroundStyle(AmoledPalette.secondaryText)
            }
            .listRowBackground(AmoledPalette.cardSurface)

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Start Weight Override")
                    Text("Leave blank to use first entry")
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.mutedText)
                }
                Spacer()
                TextField("Auto", text: $startWeightOverrideText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 90)
                    .onSubmit { commitStartWeightOverride() }
                    .onChange(of: startWeightOverrideText) { _, _ in commitStartWeightOverride() }
                Text(unit == .st ? "lbs" : unit.symbol)
                    .foregroundStyle(AmoledPalette.secondaryText)
            }
            .listRowBackground(AmoledPalette.cardSurface)

            Toggle("Start Over Baseline Date", isOn: startOverEnabledBinding)
                .listRowBackground(AmoledPalette.cardSurface)

            if activeProfile.startDate != nil {
                DatePicker(
                    "Baseline Date",
                    selection: startOverDateBinding,
                    in: ...Date(),
                    displayedComponents: .date
                )
                .listRowBackground(AmoledPalette.cardSurface)
            }
        } header: {
            Text("Profile & Goals")
        } footer: {
            Text("Setting a \"Start Over\" date resets your trend baseline and milestones from that day forward without deleting historical logs.")
        }
    }

    // MARK: - Milestones

    private var milestonesSection: some View {
        Section {
            Picker("Mode", selection: milestoneModeBinding) {
                ForEach(MilestoneMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .listRowBackground(AmoledPalette.cardSurface)

            if activeProfile.milestoneMode == .equalCount {
                Picker("Milestone Count", selection: Binding(
                    get: { activeProfile.milestoneCount },
                    set: {
                        activeProfile.milestoneCount = $0
                        WidgetSnapshotSync.publish(for: activeProfile)
                    }
                )) {
                    ForEach([5, 8, 10, 12, 15, 20], id: \.self) { count in
                        Text("\(count) equal milestones").tag(count)
                    }
                }
                .listRowBackground(AmoledPalette.cardSurface)
            } else {
                Picker("Step Size", selection: Binding(
                    get: { activeProfile.milestoneFixedStepKg },
                    set: {
                        activeProfile.milestoneFixedStepKg = $0
                        WidgetSnapshotSync.publish(for: activeProfile)
                    }
                )) {
                    Text("1.0 kg (~2.2 lbs)").tag(1.0)
                    Text("2.0 kg (~4.4 lbs)").tag(2.0)
                    Text("2.27 kg (5.0 lbs)").tag(2.26796)
                    Text("5.0 kg (~11 lbs)").tag(5.0)
                }
                .listRowBackground(AmoledPalette.cardSurface)
            }
        } header: {
            Text("Milestones")
        }
    }

    // MARK: - Smoothing Math

    private var smoothingSection: some View {
        Section {
            ForEach(SmoothingMethod.allCases) { method in
                let isSelected = activeProfile.smoothingMethod == method
                Button {
                    activeProfile.smoothingMethod = method
                    WidgetSnapshotSync.publish(for: activeProfile)
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isSelected ? accent : AmoledPalette.mutedText)
                            .padding(.top, 2)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(method.displayName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                if method == .hybrid {
                                    Text("DEFAULT")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(accent, in: Capsule())
                                }
                            }

                            Text(method.description)
                                .font(.caption2)
                                .foregroundStyle(AmoledPalette.secondaryText)
                        }
                    }
                }
                .listRowBackground(AmoledPalette.cardSurface)
            }
        } header: {
            Text("Smoothing Math")
        }
    }

    // MARK: - Appearance & Privacy

    private var appearanceSection: some View {
        Section {
            HStack {
                Label("Surface", systemImage: "moon.fill")
                    .foregroundStyle(.white)
                Spacer()
                Text("AMOLED True Black")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AmoledPalette.secondaryText)
            }
            .listRowBackground(AmoledPalette.cardSurface)

            Button {
                showingThemeSheet = true
            } label: {
                HStack {
                    Label("Accent Theme", systemImage: "paintpalette.fill")
                        .foregroundStyle(.white)
                    Spacer()
                    HStack(spacing: 8) {
                        Circle()
                            .strokeBorder(accent, lineWidth: 4)
                            .frame(width: 18, height: 18)
                        Text(activeProfile.accentTheme.displayName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(accent)
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.mutedText)
                    }
                }
            }
            .listRowBackground(AmoledPalette.cardSurface)
        } header: {
            Text("Appearance")
        }
    }

    private var unitsAndPrivacySection: some View {
        Section {
            Picker("Weight Units", selection: unitBinding) {
                ForEach(WeightUnit.allCases) { u in
                    Text(u.displayName).tag(u)
                }
            }
            .listRowBackground(AmoledPalette.cardSurface)

            Toggle(isOn: faceIDBinding) {
                Label("\(lockManager.biometryDisplayName) / Passcode Lock", systemImage: lockManager.biometryIconName)
            }
            .listRowBackground(AmoledPalette.cardSurface)
        } header: {
            Text("Units & Privacy")
        }
    }

    // MARK: - Data Tools & Dynamic Version

    private var dataToolsSection: some View {
        Section {
            Button {
                SampleDataSeeder.seedSampleEntries(for: activeProfile, context: modelContext)
                try? modelContext.save()
                syncNumericFields()
                WidgetSnapshotSync.publish(for: activeProfile)
            } label: {
                Label("Load Sample 110-Day Dataset", systemImage: "sparkles.rectangle.stack")
                    .foregroundStyle(accent)
            }
            .listRowBackground(AmoledPalette.cardSurface)

            Button(role: .destructive) {
                showingClearDataConfirm = true
            } label: {
                Label("Clear All Entries for \(activeProfile.name)", systemImage: "trash")
            }
            .listRowBackground(AmoledPalette.cardSurface)
        } header: {
            Text("Data Management")
        }
    }

    private var aboutSection: some View {
        Section {
            HStack {
                Text("TrendScale")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer()
                Text(appVersionString)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(AmoledPalette.secondaryText)
            }
            .listRowBackground(AmoledPalette.cardSurface)
        } header: {
            Text("About")
        }
    }

    // MARK: - Field Sync & Mutations

    private func syncNumericFields() {
        heightCmText = String(format: "%.0f", activeProfile.heightCm)
        let displayUnit: WeightUnit = unit == .st ? .lbs : unit
        goalWeightText = String(format: "%.1f", displayUnit.fromKg(activeProfile.goalWeightKg))
        if let startKg = activeProfile.startWeightKg {
            startWeightOverrideText = String(format: "%.1f", displayUnit.fromKg(startKg))
        } else {
            startWeightOverrideText = ""
        }
    }

    private func commitHeight() {
        if let val = Double(heightCmText.replacingOccurrences(of: ",", with: ".")), val >= 90, val <= 250 {
            activeProfile.heightCm = val
        }
    }

    private func commitGoalWeight() {
        let displayUnit: WeightUnit = unit == .st ? .lbs : unit
        if let val = Double(goalWeightText.replacingOccurrences(of: ",", with: ".")), val > 20 {
            let kg = displayUnit.toKg(val)
            if kg >= 25 && kg <= 350 {
                activeProfile.goalWeightKg = kg
                WidgetSnapshotSync.publish(for: activeProfile)
            }
        }
    }

    private func commitStartWeightOverride() {
        let trimmed = startWeightOverrideText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            activeProfile.startWeightKg = nil
            WidgetSnapshotSync.publish(for: activeProfile)
            return
        }
        let displayUnit: WeightUnit = unit == .st ? .lbs : unit
        if let val = Double(trimmed.replacingOccurrences(of: ",", with: ".")), val > 20 {
            let kg = displayUnit.toKg(val)
            if kg >= 25 && kg <= 350 {
                activeProfile.startWeightKg = kg
                WidgetSnapshotSync.publish(for: activeProfile)
            }
        }
    }

    private func createNewProfile() {
        let trimmed = newProfileName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.isEmpty ? "Profile \(allProfiles.count + 1)" : trimmed
        let nextTheme = AccentTheme.allCases[allProfiles.count % AccentTheme.allCases.count]
        let created = UserProfile(
            name: name,
            isActive: true,
            heightCm: activeProfile.heightCm,
            goalWeightKg: activeProfile.goalWeightKg,
            weightUnit: activeProfile.weightUnit,
            accentTheme: nextTheme
        )
        for p in allProfiles { p.isActive = false }
        modelContext.insert(created)
        try? modelContext.save()
        onSwitchProfile(created)
        newProfileName = ""
    }

    private func deleteActiveProfile() {
        guard allProfiles.count > 1 else { return }
        let fallback = allProfiles.first(where: { $0.id != activeProfile.id })
        modelContext.delete(activeProfile)
        if let fallback {
            fallback.isActive = true
            onSwitchProfile(fallback)
        }
        try? modelContext.save()
    }

    private func clearActiveProfileEntries() {
        for entry in (activeProfile.entries ?? []) {
            modelContext.delete(entry)
        }
        try? modelContext.save()
        WidgetSnapshotSync.publish(for: activeProfile)
    }
}

#if DEBUG
#Preview {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(for: UserProfile.self, WeightEntry.self, configurations: config)
    let profile = UserProfile(name: "Primary", goalWeightKg: 78.0)
    container.mainContext.insert(profile)
    return SettingsView(
        activeProfile: profile,
        allProfiles: [profile],
        lockManager: BiometricLockManager(),
        onSwitchProfile: { _ in }
    )
    .modelContainer(container)
    .preferredColorScheme(.dark)
}
#endif
