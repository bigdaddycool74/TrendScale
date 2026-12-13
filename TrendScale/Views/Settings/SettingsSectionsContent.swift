import SwiftUI
import SwiftData

// MARK: - 1. Profile & Goals Section Body

struct ProfileGoalsSectionBody: View {
    let activeProfile: UserProfile
    @Binding var heightCmText: String
    @Binding var goalWeightText: String
    @Binding var startWeightOverrideText: String
    let unit: WeightUnit
    let accent: Color
    let onCommitHeight: () -> Void
    let onCommitGoalWeight: () -> Void
    let onCommitStartWeightOverride: () -> Void

    private var customStartDateEnabledBinding: Binding<Bool> {
        Binding(
            get: { activeProfile.startDate != nil },
            set: { enabled in
                if enabled {
                    let defaultDate = activeProfile.sortedEntriesAscending.first?.date ?? Date()
                    activeProfile.startDate = Calendar.current.startOfDay(for: defaultDate)
                } else {
                    activeProfile.startDate = nil
                }
                WidgetSnapshotSync.publish(for: activeProfile)
            }
        )
    }

    private var startDateBinding: Binding<Date> {
        Binding(
            get: { activeProfile.startDate ?? Date() },
            set: {
                activeProfile.startDate = Calendar.current.startOfDay(for: $0)
                WidgetSnapshotSync.publish(for: activeProfile)
            }
        )
    }

    private var hasCustomStartingPoint: Bool {
        activeProfile.startDate != nil || activeProfile.startWeightKg != nil
    }

    /// Suggests the closest logged weight on or after the chosen start date so the user
    /// can tap once to fill their Starting Point weight if desired.
    private var nearestEntryForStartDate: WeightEntry? {
        guard let startDate = activeProfile.startDate else { return nil }
        let dayStart = Calendar.current.startOfDay(for: startDate)
        let sorted = activeProfile.sortedEntriesAscending
        return sorted.first(where: { $0.date >= dayStart }) ?? sorted.last
    }

    var body: some View {
        VStack(spacing: 10) {
            SettingsNumericFieldRow(
                title: "Height",
                text: $heightCmText,
                unitLabel: "cm",
                placeholder: "175",
                onCommit: onCommitHeight
            )

            SettingsNumericFieldRow(
                title: "Final Goal Weight",
                text: $goalWeightText,
                unitLabel: unit == .st ? "lbs" : unit.symbol,
                placeholder: "75.0",
                onCommit: onCommitGoalWeight
            )

            // Unified Starting Point Card (Baseline Date + Baseline Weight)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "flag.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(accent)
                    Text("Starting Point")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AmoledPalette.primaryText)

                    Spacer()

                    if hasCustomStartingPoint {
                        Button("Reset") {
                            activeProfile.startDate = nil
                            activeProfile.startWeightKg = nil
                            startWeightOverrideText = ""
                            WidgetSnapshotSync.publish(for: activeProfile)
                        }
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(accent)
                    }
                }

                Text("Anchor All Time loss, Net Change, and milestones to when your current phase began. All historical weigh-ins stay preserved in Logbook and Charts.")
                    .font(.caption2)
                    .foregroundStyle(AmoledPalette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                Toggle(isOn: customStartDateEnabledBinding) {
                    Text("Custom Start Date")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AmoledPalette.primaryText)
                }
                .tint(accent)

                if activeProfile.startDate != nil {
                    HStack {
                        Text("Baseline Date")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AmoledPalette.secondaryText)
                        Spacer()
                        DatePicker(
                            "Baseline Date",
                            selection: startDateBinding,
                            in: ...Date(),
                            displayedComponents: .date
                        )
                        .labelsHidden()
                        .tint(accent)
                    }
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Baseline Weight")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AmoledPalette.primaryText)
                        Text(activeProfile.startDate != nil ? "Blank uses first log on/after date" : "Blank uses earliest weigh-in")
                            .font(.system(size: 10))
                            .foregroundStyle(AmoledPalette.mutedText)
                    }
                    Spacer()
                    TextField("Auto", text: $startWeightOverrideText)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(AmoledPalette.primaryText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(width: 82)
                        .background(AmoledPalette.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .onSubmit { onCommitStartWeightOverride() }
                        .onChange(of: startWeightOverrideText) { _, _ in onCommitStartWeightOverride() }

                    Text(unit == .st ? "lbs" : unit.symbol)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AmoledPalette.secondaryText)
                        .frame(width: 28, alignment: .leading)
                }

                if let nearest = nearestEntryForStartDate, activeProfile.startWeightKg == nil {
                    Button {
                        let displayUnit: WeightUnit = unit == .st ? .lbs : unit
                        startWeightOverrideText = String(format: "%.1f", displayUnit.fromKg(nearest.weightKg))
                        onCommitStartWeightOverride()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles")
                                .font(.caption2)
                            Text("Use \(unit.format(nearest.weightKg, includeUnit: true, decimals: 1)) from \(nearest.date.formatted(.dateTime.month(.abbreviated).day().year()))")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

// MARK: - 2. Milestones Section Body

struct MilestonesSectionBody: View {
    let activeProfile: UserProfile
    let accent: Color

    private var milestoneModeBinding: Binding<MilestoneMode> {
        Binding(
            get: { activeProfile.milestoneMode },
            set: {
                activeProfile.milestoneMode = $0
                WidgetSnapshotSync.publish(for: activeProfile)
            }
        )
    }

    var body: some View {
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
                        .foregroundStyle(AmoledPalette.primaryText)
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
                        .foregroundStyle(AmoledPalette.primaryText)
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
}

// MARK: - 3. Smoothing Math Section Body

struct SmoothingSectionBody: View {
    let activeProfile: UserProfile
    let accent: Color

    var body: some View {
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
                                    .foregroundStyle(AmoledPalette.primaryText)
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
}

// MARK: - 4. Appearance Section Body (Theme Mode + Inline 3x3 Donut Swatch Grid)

struct AppearanceSectionBody: View {
    let activeProfile: UserProfile
    @AppStorage("appThemeMode") private var appThemeModeRaw: String = AppThemeMode.system.rawValue

    private var themeMode: AppThemeMode {
        AppThemeMode(rawValue: appThemeModeRaw) ?? .system
    }

    private var themeModeBinding: Binding<AppThemeMode> {
        Binding(
            get: { AppThemeMode(rawValue: appThemeModeRaw) ?? .system },
            set: { appThemeModeRaw = $0.rawValue }
        )
    }

    var body: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Theme Mode", systemImage: themeMode.iconName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AmoledPalette.primaryText)
                    Spacer()
                    Text(themeMode.surfaceSubtitle)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AmoledPalette.secondaryText)
                }

                Picker("Theme Mode", selection: themeModeBinding) {
                    ForEach(AppThemeMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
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
                                    .strokeBorder(isSelected ? AmoledPalette.primaryText : Color.clear, lineWidth: 2)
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
                                .foregroundStyle(isSelected ? AmoledPalette.primaryText : AmoledPalette.secondaryText)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 8)
            .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}

// MARK: - 5. Reminders Section Body (Daily Morning Weigh-In Reminder)

struct RemindersSectionBody: View {
    let notificationManager: NotificationManager
    let accent: Color

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { notificationManager.isEnabled },
            set: { notificationManager.setEnabled($0) }
        )
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: { notificationManager.reminderDate },
            set: { notificationManager.updateTime($0) }
        )
    }

    var body: some View {
        VStack(spacing: 10) {
            Toggle(isOn: enabledBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Morning Weigh-In Reminder")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AmoledPalette.primaryText)
                    Text("Daily notification that opens directly into + Log Weight")
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.mutedText)
                }
            }
            .tint(accent)
            .padding(11)
            .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            if notificationManager.isEnabled {
                HStack {
                    Label("Reminder Time", systemImage: "clock.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AmoledPalette.primaryText)
                    Spacer()
                    DatePicker(
                        "Reminder Time",
                        selection: timeBinding,
                        displayedComponents: .hourAndMinute
                    )
                    .labelsHidden()
                    .tint(accent)
                }
                .padding(11)
                .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if notificationManager.permissionDenied {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.warningAmber)
                        Text("Notifications are currently disabled for TrendScale in iOS Settings.")
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.warningAmber)
                    }

                    Button {
                        notificationManager.openSystemSettings()
                    } label: {
                        Text("Open iOS Settings")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(accent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(10)
                .background(AmoledPalette.warningAmber.opacity(0.10), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            }
        }
    }
}

// MARK: - 6. Units & Privacy Section Body

struct UnitsPrivacySectionBody: View {
    let activeProfile: UserProfile
    let lockManager: BiometricLockManager
    let accent: Color
    let onUnitChanged: () -> Void

    private var unitBinding: Binding<WeightUnit> {
        Binding(
            get: { activeProfile.weightUnit },
            set: { newUnit in
                activeProfile.weightUnit = newUnit
                onUnitChanged()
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

    var body: some View {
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
                    .foregroundStyle(AmoledPalette.primaryText)
            }
            .tint(accent)
            .padding(11)
            .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

// MARK: - 6. Sync & Data Section Body

struct SyncDataSectionBody: View {
    @Environment(\.modelContext) private var modelContext

    let activeProfile: UserProfile
    let healthKit: HealthKitManager
    let isActiveProfileLinkedToHealth: Bool
    let otherHealthLinkedProfile: UserProfile?
    let isCloudKitLive: Bool
    let cloudKitDetail: String
    let exportDocument: WeightCSVDocument
    let hasEntries: Bool
    let accent: Color
    let onSyncNumericFields: () -> Void
    let onRequestReassignHealth: () -> Void
    let onRequestImportCSV: () -> Void
    let onRequestClearData: () -> Void

    var body: some View {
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
                            .foregroundStyle(AmoledPalette.primaryText)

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
                            .background(AmoledPalette.subtleFill, in: Capsule())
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
                                onSyncNumericFields()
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
                                .background(AmoledPalette.subtleFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .foregroundStyle(AmoledPalette.secondaryText)
                        }
                        .buttonStyle(.plain)
                    }
                } else if otherHealthLinkedProfile != nil {
                    Button(action: onRequestReassignHealth) {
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
                            onSyncNumericFields()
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
                        .foregroundStyle(AmoledPalette.primaryText)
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
                .disabled(!hasEntries)

                Button(action: onRequestImportCSV) {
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
                    onSyncNumericFields()
                    WidgetSnapshotSync.publish(for: activeProfile)
                } label: {
                    Text("Load Sample Data")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AmoledPalette.primaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                Button(role: .destructive, action: onRequestClearData) {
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
}
