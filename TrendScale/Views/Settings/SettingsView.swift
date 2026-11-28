import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext

    let activeProfile: UserProfile
    let allProfiles: [UserProfile]
    let summary: TrendSummary
    let lockManager: BiometricLockManager
    @Binding var openProfilesManager: Bool
    let onSwitchProfile: (UserProfile) -> Void

    enum CollapsibleSection: String, CaseIterable, Identifiable {
        case profileGoals
        case milestones
        case smoothing
        case appearance
        case unitsPrivacy
        case syncData

        var id: String { rawValue }
    }

    @State private var healthKit = HealthKitManager.shared
    /// All sections default to collapsed so Settings fits cleanly on a single screen.
    @State private var expandedSections: Set<CollapsibleSection> = []
    @State private var editingProfile: UserProfile? = nil
    @State private var showingManageProfiles: Bool = false
    @State private var showingImporter: Bool = false
    @State private var importAlertTitle: String = ""
    @State private var importAlertMessage: String = ""
    @State private var showingImportAlert: Bool = false
    @State private var showingClearDataConfirm: Bool = false
    @State private var showingReassignHealthConfirm: Bool = false

    private var isCloudKitLive: Bool {
        TrendScaleApp.isCloudKitConfigured && FileManager.default.ubiquityIdentityToken != nil
    }

    private var cloudKitDetail: String {
        TrendScaleApp.cloudKitStatusDetail
    }

    private var isActiveProfileLinkedToHealth: Bool {
        healthKit.isLinked(to: activeProfile)
    }

    private var otherHealthLinkedProfile: UserProfile? {
        guard healthKit.isConnected, let linkedId = healthKit.linkedProfileId, linkedId != activeProfile.id else {
            return nil
        }
        return allProfiles.first(where: { $0.id == linkedId })
    }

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

    private var exportDocument: WeightCSVDocument {
        CSVService.generateExportDocument(profile: activeProfile, trendLookup: summary.trendLookupByEntryId)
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

                ScrollView {
                    VStack(spacing: 10) {
                        // Compact Active Profile Banner (inline Rename + Manage Profiles)
                        activeProfileHeaderCard

                        // 1. Profile & Goals
                        collapsibleCard(
                            section: .profileGoals,
                            icon: "figure.stand",
                            iconColor: accent,
                            title: "Profile & Goals",
                            subtitle: profileGoalsSubtitle
                        ) {
                            profileGoalsBody
                        }

                        // 2. Milestones
                        collapsibleCard(
                            section: .milestones,
                            icon: "flag.checkered.2.crossed",
                            iconColor: AmoledPalette.warningAmber,
                            title: "Milestones",
                            subtitle: milestonesSubtitle
                        ) {
                            milestonesBody
                        }

                        // 3. Smoothing Math
                        collapsibleCard(
                            section: .smoothing,
                            icon: "waveform.path.ecg",
                            iconColor: Color(hex: 0x06B6D4),
                            title: "Smoothing Math",
                            subtitle: activeProfile.smoothingMethod.displayName
                        ) {
                            smoothingBody
                        }

                        // 4. Appearance
                        collapsibleCard(
                            section: .appearance,
                            icon: "paintpalette.fill",
                            iconColor: accent,
                            title: "Appearance",
                            subtitle: "AMOLED • \(activeProfile.accentTheme.displayName)"
                        ) {
                            appearanceBody
                        }

                        // 5. Units & Privacy
                        collapsibleCard(
                            section: .unitsPrivacy,
                            icon: "lock.shield.fill",
                            iconColor: AmoledPalette.positiveGreen,
                            title: "Units & Privacy",
                            subtitle: unitsPrivacySubtitle
                        ) {
                            unitsPrivacyBody
                        }

                        // 6. Sync & Data
                        collapsibleCard(
                            section: .syncData,
                            icon: "arrow.triangle.2.circlepath.icloud.fill",
                            iconColor: .pink,
                            title: "Sync & Data",
                            subtitle: syncDataSubtitle
                        ) {
                            syncDataBody
                        }

                        // Dynamic Version Footer
                        HStack {
                            Text("TrendScale")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AmoledPalette.mutedText)
                            Text("•")
                                .font(.caption2)
                                .foregroundStyle(AmoledPalette.mutedText)
                            Text(appVersionString)
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(AmoledPalette.secondaryText)
                        }
                        .padding(.top, 8)
                        .padding(.bottom, 24)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.large)
            .onAppear {
                if !didSyncFields {
                    didSyncFields = true
                    syncNumericFields()
                }
                if openProfilesManager {
                    openProfilesManager = false
                    showingManageProfiles = true
                }
            }
            .onChange(of: openProfilesManager) { _, shouldOpen in
                if shouldOpen {
                    openProfilesManager = false
                    showingManageProfiles = true
                }
            }
            .onChange(of: activeProfile.id) { _, _ in
                syncNumericFields()
            }
            .sheet(item: $editingProfile) { target in
                EditProfileSheet(profile: target)
            }
            .sheet(isPresented: $showingManageProfiles) {
                ManageProfilesSheet(
                    activeProfile: activeProfile,
                    allProfiles: allProfiles,
                    onSwitchProfile: onSwitchProfile
                )
            }
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: [.commaSeparatedText, .plainText],
                allowsMultipleSelection: false
            ) { result in
                handleCSVImport(result: result)
            }
            .alert(importAlertTitle, isPresented: $showingImportAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(importAlertMessage)
            }
            .confirmationDialog("Clear All Entries?", isPresented: $showingClearDataConfirm, titleVisibility: .visible) {
                Button("Delete All Weigh-Ins for \(activeProfile.name)", role: .destructive) {
                    clearActiveProfileEntries()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently deletes all weigh-in records for \(activeProfile.name).")
            }
            .confirmationDialog("Switch Apple Health Profile?", isPresented: $showingReassignHealthConfirm, titleVisibility: .visible) {
                Button("Link Apple Health to \(activeProfile.name)") {
                    Task {
                        await healthKit.syncNow(for: activeProfile, context: modelContext)
                        syncNumericFields()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Apple Health tracks one person per iPhone. Linking \(activeProfile.name) will unlink \(otherHealthLinkedProfile?.name ?? "the previous profile") so data never mixes.")
            }
        }
    }

    // MARK: - Active Profile Header Card (Rename + Switch/Manage)

    private var activeProfileHeaderCard: some View {
        HStack(spacing: 12) {
            Button {
                editingProfile = activeProfile
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(accent.opacity(0.18))
                            .frame(width: 44, height: 44)
                        Circle()
                            .strokeBorder(accent.opacity(0.65), lineWidth: 1.5)
                            .frame(width: 44, height: 44)
                        Text(activeProfile.name.first.map { String($0).uppercased() } ?? "P")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(accent)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(activeProfile.name)
                                .font(.headline.weight(.bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)

                            Image(systemName: "pencil")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(accent)
                        }

                        Text("\(summary.allPoints.count) \(summary.allPoints.count == 1 ? "entry" : "entries") • Tap to rename")
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.secondaryText)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                showingManageProfiles = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "person.2.fill")
                        .font(.caption2)
                    Text(allProfiles.count > 1 ? "Profiles (\(allProfiles.count))" : "Profiles")
                        .font(.caption.weight(.bold))
                }
                .foregroundStyle(accent)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(accent.opacity(0.14), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(AmoledPalette.cardSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(accent.opacity(0.32), lineWidth: 1)
                )
        )
    }

    // MARK: - Collapsible Card Container

    private func collapsibleCard<Content: View>(
        section: CollapsibleSection,
        icon: String,
        iconColor: Color,
        title: String,
        subtitle: String,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        let isExpanded = expandedSections.contains(section)

        return VStack(spacing: 0) {
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    if isExpanded {
                        expandedSections.remove(section)
                    } else {
                        expandedSections.insert(section)
                    }
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(iconColor)
                        .frame(width: 34, height: 34)
                        .background(iconColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.secondaryText)
                            .lineLimit(1)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(isExpanded ? accent : AmoledPalette.mutedText)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                Divider()
                    .overlay(AmoledPalette.hairline)
                    .padding(.horizontal, 14)

                VStack(alignment: .leading, spacing: 12) {
                    content()
                }
                .padding(14)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(AmoledPalette.cardSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(isExpanded ? accent.opacity(0.35) : AmoledPalette.hairline, lineWidth: 1)
                )
        )
    }

    // MARK: - Section Subtitles

    private var profileGoalsSubtitle: String {
        let h = "\(Int(activeProfile.heightCm.rounded())) cm"
        let g = "Goal \(unit.format(activeProfile.goalWeightKg))"
        return "\(h) • \(g)"
    }

    private var milestonesSubtitle: String {
        if activeProfile.milestoneMode == .equalCount {
            return "Equal Milestones • \(activeProfile.milestoneCount)"
        } else {
            return "Fixed Steps • \(unit.format(activeProfile.milestoneFixedStepKg, includeUnit: true, decimals: 1))"
        }
    }

    private var unitsPrivacySubtitle: String {
        let lockLabel = "\(lockManager.biometryDisplayName) \(activeProfile.useFaceIDLock ? "On" : "Off")"
        return "\(unit.symbol) • \(lockLabel)"
    }

    private var syncDataSubtitle: String {
        let hk: String
        if isActiveProfileLinkedToHealth {
            hk = "HealthKit Active"
        } else if otherHealthLinkedProfile != nil {
            hk = "Private (Health on \(otherHealthLinkedProfile?.name ?? "Other"))"
        } else {
            hk = "HealthKit Off"
        }
        let icloud = isCloudKitLive ? "iCloud Active" : "Local Storage"
        return "\(hk) • \(icloud)"
    }

    // MARK: - 1. Profile & Goals Body

    private var profileGoalsBody: some View {
        VStack(spacing: 10) {
            numericFieldRow(title: "Height", text: $heightCmText, unitLabel: "cm", placeholder: "175") {
                commitHeight()
            }

            numericFieldRow(
                title: "Final Goal Weight",
                text: $goalWeightText,
                unitLabel: unit == .st ? "lbs" : unit.symbol,
                placeholder: "75.0"
            ) {
                commitGoalWeight()
            }

            numericFieldRow(
                title: "Start Weight Override",
                subtitle: "Blank uses first entry",
                text: $startWeightOverrideText,
                unitLabel: unit == .st ? "lbs" : unit.symbol,
                placeholder: "Auto"
            ) {
                commitStartWeightOverride()
            }

            Toggle(isOn: startOverEnabledBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Start Over Baseline Date")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                    Text("Resets milestones & trend baseline without deleting logs")
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.mutedText)
                }
            }
            .tint(accent)
            .padding(11)
            .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            if activeProfile.startDate != nil {
                HStack {
                    Text("Baseline Date")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                    Spacer()
                    DatePicker(
                        "Baseline Date",
                        selection: startOverDateBinding,
                        in: ...Date(),
                        displayedComponents: .date
                    )
                    .labelsHidden()
                    .tint(accent)
                }
                .padding(11)
                .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private func numericFieldRow(
        title: String,
        subtitle: String? = nil,
        text: Binding<String>,
        unitLabel: String,
        placeholder: String,
        onCommit: @escaping () -> Void
    ) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.mutedText)
                }
            }
            Spacer()
            TextField(placeholder, text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(width: 82)
                .background(AmoledPalette.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .onSubmit { onCommit() }
                .onChange(of: text.wrappedValue) { _, _ in onCommit() }

            Text(unitLabel)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AmoledPalette.secondaryText)
                .frame(width: 28, alignment: .leading)
        }
        .padding(11)
        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - 2. Milestones Body

    private var milestonesBody: some View {
        VStack(spacing: 10) {
            Picker("Mode", selection: milestoneModeBinding) {
                ForEach(MilestoneMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if activeProfile.milestoneMode == .equalCount {
                HStack {
                    Text("Milestone Count")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                    Spacer()
                    Picker("Count", selection: Binding(
                        get: { activeProfile.milestoneCount },
                        set: {
                            activeProfile.milestoneCount = $0
                            WidgetSnapshotSync.publish(for: activeProfile)
                        }
                    )) {
                        ForEach([5, 8, 10, 12, 15, 20], id: \.self) { count in
                            Text("\(count) milestones").tag(count)
                        }
                    }
                    .tint(accent)
                }
                .padding(11)
                .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                HStack {
                    Text("Step Increment")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                    Spacer()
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
                    .tint(accent)
                }
                .padding(11)
                .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    // MARK: - 3. Smoothing Math Body

    private var smoothingBody: some View {
        VStack(spacing: 8) {
            ForEach(SmoothingMethod.allCases) { method in
                let isSelected = activeProfile.smoothingMethod == method
                Button {
                    activeProfile.smoothingMethod = method
                    WidgetSnapshotSync.publish(for: activeProfile)
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isSelected ? accent : AmoledPalette.mutedText)
                            .padding(.top, 2)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(method.displayName)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                if method == .hybrid {
                                    Text("DEFAULT")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(accent, in: Capsule())
                                }
                            }
                            Text(method.description)
                                .font(.caption2)
                                .foregroundStyle(AmoledPalette.secondaryText)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(AmoledPalette.elevatedSurface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(isSelected ? accent.opacity(0.45) : Color.clear, lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - 4. Appearance Body (Inline 3x3 Donut Swatch Grid)

    private var appearanceBody: some View {
        VStack(spacing: 12) {
            HStack {
                Label("Surface", systemImage: "moon.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer()
                Text("AMOLED True Black (#000000)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AmoledPalette.secondaryText)
            }
            .padding(10)
            .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ],
                spacing: 14
            ) {
                ForEach(AccentTheme.allCases) { theme in
                    let isSelected = activeProfile.accentTheme == theme
                    Button {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) {
                            activeProfile.accentTheme = theme
                            WidgetSnapshotSync.publish(for: activeProfile)
                        }
                    } label: {
                        VStack(spacing: 6) {
                            ZStack {
                                Circle()
                                    .strokeBorder(isSelected ? Color.white : Color.clear, lineWidth: 2)
                                    .frame(width: 54, height: 54)
                                Circle()
                                    .strokeBorder(
                                        AngularGradient(
                                            colors: [theme.primaryColor, theme.secondaryColor, theme.primaryColor],
                                            center: .center
                                        ),
                                        lineWidth: 10
                                    )
                                    .frame(width: 44, height: 44)
                                Circle()
                                    .fill(AmoledPalette.background)
                                    .frame(width: 24, height: 24)
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(theme.primaryColor)
                                }
                            }
                            Text(theme.displayName)
                                .font(.caption2.weight(isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? .white : AmoledPalette.secondaryText)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 8)
            .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    // MARK: - 5. Units & Privacy Body

    private var unitsPrivacyBody: some View {
        VStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Weight Units")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AmoledPalette.secondaryText)

                Picker("Weight Units", selection: unitBinding) {
                    ForEach(WeightUnit.allCases) { u in
                        Text(u.symbol).tag(u)
                    }
                }
                .pickerStyle(.segmented)
            }
            .padding(11)
            .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            Toggle(isOn: faceIDBinding) {
                Label("\(lockManager.biometryDisplayName) / Passcode Lock", systemImage: lockManager.biometryIconName)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
            }
            .tint(accent)
            .padding(11)
            .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    // MARK: - 6. Sync & Data Body (HealthKit, iCloud, Widgets, CSV, Sample/Clear)

    private var syncDataBody: some View {
        VStack(spacing: 10) {
            // Apple HealthKit Card
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(.pink)
                        .frame(width: 28, height: 28)
                        .background(Color.pink.opacity(0.16), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Apple Health Sync")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)

                        if !healthKit.isHealthDataAvailable {
                            Text("Unavailable on this device")
                                .font(.caption2)
                                .foregroundStyle(AmoledPalette.mutedText)
                        } else if isActiveProfileLinkedToHealth {
                            if let lastSync = healthKit.lastSyncDate {
                                Text("Linked to \(activeProfile.name) • \(lastSync.formatted(.relative(presentation: .named)))")
                                    .font(.caption2)
                                    .foregroundStyle(AmoledPalette.positiveGreen)
                            } else {
                                Text("Linked to \(activeProfile.name) • Two-way sync active")
                                    .font(.caption2)
                                    .foregroundStyle(AmoledPalette.positiveGreen)
                            }
                        } else if let owner = otherHealthLinkedProfile {
                            Text("Linked to \(owner.name) • \(activeProfile.name) stays private")
                                .font(.caption2)
                                .foregroundStyle(AmoledPalette.secondaryText)
                        } else {
                            Text("Full history import + live smart-scale sync")
                                .font(.caption2)
                                .foregroundStyle(AmoledPalette.secondaryText)
                        }
                    }

                    Spacer()

                    if healthKit.isSyncing {
                        ProgressView().tint(accent)
                    } else if isActiveProfileLinkedToHealth {
                        Text("Active")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AmoledPalette.positiveGreen)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(AmoledPalette.positiveGreen.opacity(0.15), in: Capsule())
                    } else if otherHealthLinkedProfile != nil {
                        Text("Isolated")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(AmoledPalette.secondaryText)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.white.opacity(0.08), in: Capsule())
                    }
                }

                if let owner = otherHealthLinkedProfile {
                    Text("Apple Health tracks one person per iPhone. Entries logged in \(activeProfile.name) stay private and will not mix with \(owner.name)'s Apple Health data.")
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.secondaryText)
                }

                if isActiveProfileLinkedToHealth && !healthKit.lastSyncSummary.isEmpty {
                    Text(healthKit.lastSyncSummary)
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.secondaryText)
                }

                if let err = healthKit.errorMessage {
                    Text(err)
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.negativeRed)
                }

                if isActiveProfileLinkedToHealth, let bundleWarning = healthKit.signingBundleIdWarning {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.warningAmber)
                        Text(bundleWarning)
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.warningAmber)
                    }
                    .padding(8)
                    .background(AmoledPalette.warningAmber.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                if isActiveProfileLinkedToHealth {
                    HStack(spacing: 8) {
                        Button {
                            Task {
                                await healthKit.syncNow(for: activeProfile, context: modelContext)
                                syncNumericFields()
                            }
                        } label: {
                            HStack {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                Text("Sync Apple Health Now")
                                    .fontWeight(.semibold)
                            }
                            .font(.caption)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .foregroundStyle(accent)
                        }
                        .buttonStyle(.plain)
                        .disabled(healthKit.isSyncing || !healthKit.isHealthDataAvailable)

                        Button {
                            healthKit.disconnect()
                        } label: {
                            Text("Unlink")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .foregroundStyle(AmoledPalette.secondaryText)
                        }
                        .buttonStyle(.plain)
                    }
                } else if otherHealthLinkedProfile != nil {
                    Button {
                        showingReassignHealthConfirm = true
                    } label: {
                        Text("Switch Apple Health Sync to \(activeProfile.name)")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .foregroundStyle(AmoledPalette.secondaryText)
                    }
                    .buttonStyle(.plain)
                    .disabled(healthKit.isSyncing || !healthKit.isHealthDataAvailable)
                } else {
                    Button {
                        Task {
                            await healthKit.syncNow(for: activeProfile, context: modelContext)
                            syncNumericFields()
                        }
                    } label: {
                        HStack {
                            Image(systemName: "arrow.triangle.2.circlepath")
                            Text("Connect & Sync \(activeProfile.name) with Apple Health")
                                .fontWeight(.semibold)
                        }
                        .font(.caption)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(accent)
                    }
                    .buttonStyle(.plain)
                    .disabled(healthKit.isSyncing || !healthKit.isHealthDataAvailable)
                }
            }
            .padding(11)
            .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            // Real iCloud Sync Status
            HStack(spacing: 10) {
                Image(systemName: "icloud.fill")
                    .foregroundStyle(.cyan)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(isCloudKitLive ? "iCloud Sync: Active" : "Storage: On-Device Only")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                    Text(cloudKitDetail)
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.secondaryText)
                }
                Spacer()
                Circle()
                    .fill(isCloudKitLive ? AmoledPalette.positiveGreen : AmoledPalette.warningAmber)
                    .frame(width: 8, height: 8)
            }
            .padding(11)
            .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            // CSV Export & Import Row
            HStack(spacing: 8) {
                ShareLink(
                    item: exportDocument,
                    preview: SharePreview(exportDocument.filename, image: Image(systemName: "doc.text"))
                ) {
                    Label("Export CSV", systemImage: "square.and.arrow.up")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .disabled(summary.allPoints.isEmpty)

                Button {
                    showingImporter = true
                } label: {
                    Label("Import CSV", systemImage: "square.and.arrow.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            // Sample Data & Clear Data
            HStack(spacing: 8) {
                Button {
                    SampleDataSeeder.seedSampleEntries(for: activeProfile, context: modelContext)
                    try? modelContext.save()
                    syncNumericFields()
                    WidgetSnapshotSync.publish(for: activeProfile)
                } label: {
                    Text("Load Sample Data")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                Button(role: .destructive) {
                    showingClearDataConfirm = true
                } label: {
                    Text("Clear Entries")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AmoledPalette.negativeRed)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(AmoledPalette.negativeRed.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Field Sync, CSV Import & Data Mutations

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

    private func clearActiveProfileEntries() {
        for entry in (activeProfile.entries ?? []) {
            modelContext.delete(entry)
        }
        try? modelContext.save()
        WidgetSnapshotSync.publish(for: activeProfile)
    }

    private func handleCSVImport(result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            importAlertTitle = "Import Failed"
            importAlertMessage = error.localizedDescription
            showingImportAlert = true

        case .success(let urls):
            guard let url = urls.first else { return }
            let didStartAccess = url.startAccessingSecurityScopedResource()
            defer {
                if didStartAccess { url.stopAccessingSecurityScopedResource() }
            }

            do {
                let rawText = try String(contentsOf: url, encoding: .utf8)
                let parsed = CSVService.parseCSV(rawText, fallbackUnit: activeProfile.weightUnit)
                let dedup = CSVService.deduplicate(rows: parsed.rows, existingEntries: activeProfile.entries ?? [])

                var profileEntries = activeProfile.entries ?? []
                for row in dedup.uniqueRows {
                    let entry = WeightEntry(
                        weightKg: row.weightKg,
                        date: row.date,
                        note: row.note,
                        appleHealthId: row.appleHealthId,
                        source: row.source,
                        profile: activeProfile
                    )
                    modelContext.insert(entry)
                    profileEntries.append(entry)
                }
                activeProfile.entries = profileEntries
                try modelContext.save()
                WidgetSnapshotSync.publish(for: activeProfile)

                importAlertTitle = "Import Complete (\(parsed.formatName))"
                importAlertMessage = "Imported \(dedup.uniqueRows.count) weigh-in(s). Skipped \(dedup.skippedDuplicates) duplicate(s) and \(parsed.invalidCount) unrecognized row(s)."
                showingImportAlert = true
            } catch {
                importAlertTitle = "Could Not Read File"
                importAlertMessage = error.localizedDescription
                showingImportAlert = true
            }
        }
    }
}

#if DEBUG
#Preview {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(for: UserProfile.self, WeightEntry.self, configurations: config)
    let profile = UserProfile(name: "Primary", goalWeightKg: 78.0)
    container.mainContext.insert(profile)
    let summary = TrendEngine.analyze(profile: profile)
    return SettingsView(
        activeProfile: profile,
        allProfiles: [profile],
        summary: summary,
        lockManager: BiometricLockManager(),
        openProfilesManager: .constant(false),
        onSwitchProfile: { _ in }
    )
    .modelContainer(container)
    .preferredColorScheme(.dark)
}
#endif
