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
        case reminders
        case unitsPrivacy
        case syncData

        var id: String { rawValue }
    }

    @State private var healthKit = HealthKitManager.shared
    @State private var notificationManager = NotificationManager.shared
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

    @State private var goalWeightText: String = ""
    @State private var startWeightOverrideText: String = ""
    @State private var heightCmText: String = ""
    @State private var didSyncFields: Bool = false

    @AppStorage("appThemeMode") private var appThemeModeRaw: String = AppThemeMode.system.rawValue

    private var themeMode: AppThemeMode {
        AppThemeMode(rawValue: appThemeModeRaw) ?? .system
    }

    private var unit: WeightUnit { activeProfile.weightUnit }
    private var accent: Color { activeProfile.accentTheme.primaryColor }

    private var isCloudKitLive: Bool {
        TrendScaleApp.isCloudKitConfigured && FileManager.default.ubiquityIdentityToken != nil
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

    private var appVersionString: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.2"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "2"
        return "Version \(short) (Build \(build))"
    }

    private var exportDocument: WeightCSVDocument {
        CSVService.generateExportDocument(profile: activeProfile, trendLookup: summary.trendLookupByEntryId)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AmoledPalette.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 10) {
                        SettingsProfileHeaderCard(
                            profile: activeProfile,
                            entryCount: summary.allPoints.count,
                            profileCount: allProfiles.count,
                            accent: accent,
                            onRenameTap: { editingProfile = activeProfile },
                            onManageProfilesTap: { showingManageProfiles = true }
                        )

                        SettingsAccordionRow(
                            icon: "figure.stand",
                            iconColor: accent,
                            title: "Profile & Goals",
                            subtitle: profileGoalsSubtitle,
                            accent: accent,
                            isExpanded: expandedSections.contains(.profileGoals),
                            onToggle: { toggleSection(.profileGoals) }
                        ) {
                            ProfileGoalsSectionBody(
                                activeProfile: activeProfile,
                                heightCmText: $heightCmText,
                                goalWeightText: $goalWeightText,
                                startWeightOverrideText: $startWeightOverrideText,
                                unit: unit,
                                accent: accent,
                                onCommitHeight: commitHeight,
                                onCommitGoalWeight: commitGoalWeight,
                                onCommitStartWeightOverride: commitStartWeightOverride
                            )
                        }

                        SettingsAccordionRow(
                            icon: "flag.checkered.2.crossed",
                            iconColor: AmoledPalette.warningAmber,
                            title: "Milestones",
                            subtitle: milestonesSubtitle,
                            accent: accent,
                            isExpanded: expandedSections.contains(.milestones),
                            onToggle: { toggleSection(.milestones) }
                        ) {
                            MilestonesSectionBody(activeProfile: activeProfile, accent: accent)
                        }

                        SettingsAccordionRow(
                            icon: "waveform.path.ecg",
                            iconColor: Color(hex: 0x06B6D4),
                            title: "Smoothing Math",
                            subtitle: activeProfile.smoothingMethod.displayName,
                            accent: accent,
                            isExpanded: expandedSections.contains(.smoothing),
                            onToggle: { toggleSection(.smoothing) }
                        ) {
                            SmoothingSectionBody(activeProfile: activeProfile, accent: accent)
                        }

                        SettingsAccordionRow(
                            icon: "paintpalette.fill",
                            iconColor: accent,
                            title: "Appearance",
                            subtitle: "\(themeMode.displayName) • \(activeProfile.accentTheme.displayName)",
                            accent: accent,
                            isExpanded: expandedSections.contains(.appearance),
                            onToggle: { toggleSection(.appearance) }
                        ) {
                            AppearanceSectionBody(activeProfile: activeProfile)
                        }

                        SettingsAccordionRow(
                            icon: "bell.badge.fill",
                            iconColor: Color(hex: 0xF97316),
                            title: "Reminders",
                            subtitle: remindersSubtitle,
                            accent: accent,
                            isExpanded: expandedSections.contains(.reminders),
                            onToggle: { toggleSection(.reminders) }
                        ) {
                            RemindersSectionBody(
                                notificationManager: notificationManager,
                                accent: accent
                            )
                        }

                        SettingsAccordionRow(
                            icon: "lock.shield.fill",
                            iconColor: AmoledPalette.positiveGreen,
                            title: "Units & Privacy",
                            subtitle: unitsPrivacySubtitle,
                            accent: accent,
                            isExpanded: expandedSections.contains(.unitsPrivacy),
                            onToggle: { toggleSection(.unitsPrivacy) }
                        ) {
                            UnitsPrivacySectionBody(
                                activeProfile: activeProfile,
                                lockManager: lockManager,
                                accent: accent,
                                onUnitChanged: syncNumericFields
                            )
                        }

                        SettingsAccordionRow(
                            icon: "arrow.triangle.2.circlepath.icloud.fill",
                            iconColor: .pink,
                            title: "Sync & Data",
                            subtitle: syncDataSubtitle,
                            accent: accent,
                            isExpanded: expandedSections.contains(.syncData),
                            onToggle: { toggleSection(.syncData) }
                        ) {
                            SyncDataSectionBody(
                                activeProfile: activeProfile,
                                healthKit: healthKit,
                                isActiveProfileLinkedToHealth: isActiveProfileLinkedToHealth,
                                otherHealthLinkedProfile: otherHealthLinkedProfile,
                                isCloudKitLive: isCloudKitLive,
                                cloudKitDetail: TrendScaleApp.cloudKitStatusDetail,
                                exportDocument: exportDocument,
                                hasEntries: !summary.allPoints.isEmpty,
                                accent: accent,
                                onSyncNumericFields: syncNumericFields,
                                onRequestReassignHealth: { showingReassignHealthConfirm = true },
                                onRequestImportCSV: { showingImporter = true },
                                onRequestClearData: { showingClearDataConfirm = true }
                            )
                        }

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
                notificationManager.refreshAuthorizationStatus()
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
                if let alert = CSVService.importFromFileResult(result, into: activeProfile, context: modelContext) {
                    importAlertTitle = alert.title
                    importAlertMessage = alert.message
                    showingImportAlert = true
                }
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

    // MARK: - Section Subtitles & Toggle

    private func toggleSection(_ section: CollapsibleSection) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            if expandedSections.contains(section) {
                expandedSections.remove(section)
            } else {
                expandedSections.insert(section)
            }
        }
    }

    private var profileGoalsSubtitle: String {
        let h = "\(Int(activeProfile.heightCm.rounded())) cm"
        let g = "Goal \(unit.format(activeProfile.goalWeightKg))"
        if let startDate = activeProfile.startDate {
            let d = startDate.formatted(.dateTime.month(.abbreviated).day())
            return "\(h) • \(g) • From \(d)"
        }
        return "\(h) • \(g)"
    }

    private var milestonesSubtitle: String {
        if activeProfile.milestoneMode == .equalCount {
            return "Equal Milestones • \(activeProfile.milestoneCount)"
        } else {
            return "Fixed Steps • \(unit.format(activeProfile.milestoneFixedStepKg, includeUnit: true, decimals: 1))"
        }
    }

    private var remindersSubtitle: String {
        if notificationManager.isEnabled {
            return "Daily • \(notificationManager.formattedTime)"
        }
        return "Off"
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

    // MARK: - Field Sync & Data Mutations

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
