import SwiftUI
import SwiftData

/// Modal sheet to rename any profile (including Primary) and pick its accent color dot.
struct EditProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let profile: UserProfile

    @State private var nameText: String = ""
    @State private var selectedTheme: AccentTheme = .sapphire
    @State private var didInit: Bool = false

    private var accent: Color { selectedTheme.primaryColor }

    var body: some View {
        NavigationStack {
            ZStack {
                AmoledPalette.background.ignoresSafeArea()

                VStack(spacing: 20) {
                    // Avatar preview
                    ZStack {
                        Circle()
                            .fill(accent.opacity(0.18))
                            .frame(width: 74, height: 74)
                        Circle()
                            .strokeBorder(accent, lineWidth: 2.5)
                            .frame(width: 74, height: 74)
                        Text(avatarInitial)
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .foregroundStyle(accent)
                    }
                    .padding(.top, 8)

                    // Profile Name TextField
                    VStack(alignment: .leading, spacing: 8) {
                        Text("PROFILE NAME")
                            .font(.caption2.weight(.bold))
                            .tracking(1.0)
                            .foregroundStyle(AmoledPalette.secondaryText)

                        TextField("Enter your name", text: $nameText)
                            .textInputAutocapitalization(.words)
                            .disableAutocorrection(true)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(13)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(AmoledPalette.elevatedSurface)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(accent.opacity(0.5), lineWidth: 1)
                                    )
                            )
                    }
                    .amoledCard()

                    // Accent Color Dot Picker
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("PROFILE ACCENT COLOR")
                                .font(.caption2.weight(.bold))
                                .tracking(1.0)
                                .foregroundStyle(AmoledPalette.secondaryText)
                            Spacer()
                            Text(selectedTheme.displayName)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(accent)
                        }

                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 9), spacing: 10) {
                            ForEach(AccentTheme.allCases) { theme in
                                let isSelected = selectedTheme == theme
                                Button {
                                    withAnimation(.spring(response: 0.2, dampingFraction: 0.75)) {
                                        selectedTheme = theme
                                    }
                                } label: {
                                    ZStack {
                                        Circle()
                                            .strokeBorder(isSelected ? Color.white : Color.clear, lineWidth: 2)
                                            .frame(width: 32, height: 32)
                                        Circle()
                                            .fill(theme.primaryColor)
                                            .frame(width: 24, height: 24)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .amoledCard()

                    Spacer()
                }
                .padding(.horizontal, 16)
            }
            .navigationTitle("Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(AmoledPalette.secondaryText)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveChanges() }
                        .fontWeight(.bold)
                        .foregroundStyle(accent)
                        .disabled(nameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                guard !didInit else { return }
                didInit = true
                nameText = profile.name
                selectedTheme = profile.accentTheme
            }
        }
        .presentationDetents([.height(420), .medium])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }

    private var avatarInitial: String {
        let trimmed = nameText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.first.map { String($0).uppercased() } ?? "P"
    }

    private func saveChanges() {
        let trimmed = nameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        profile.name = trimmed
        profile.accentTheme = selectedTheme
        try? modelContext.save()
        WidgetSnapshotSync.publish(for: profile)
        dismiss()
    }
}

/// Full profile management sheet reachable from Settings or Summary's "View All Profiles..." menu.
struct ManageProfilesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let activeProfile: UserProfile
    let allProfiles: [UserProfile]
    let onSwitchProfile: (UserProfile) -> Void

    @State private var editingProfile: UserProfile? = nil
    @State private var showingNewProfileAlert: Bool = false
    @State private var newProfileName: String = ""

    private var accent: Color { activeProfile.accentTheme.primaryColor }

    var body: some View {
        NavigationStack {
            ZStack {
                AmoledPalette.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(allProfiles) { item in
                            profileRow(item)
                        }

                        Button {
                            newProfileName = ""
                            showingNewProfileAlert = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "person.badge.plus")
                                Text("Add New Profile")
                                    .fontWeight(.bold)
                            }
                            .font(.subheadline)
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .padding(.top, 4)
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Manage Profiles")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.bold)
                        .foregroundStyle(accent)
                }
            }
            .sheet(item: $editingProfile) { target in
                EditProfileSheet(profile: target)
            }
            .alert("New Profile", isPresented: $showingNewProfileAlert) {
                TextField("Name (e.g. Alex, Bulk, Partner)", text: $newProfileName)
                Button("Create") { createProfile() }
                Button("Cancel", role: .cancel) { newProfileName = "" }
            } message: {
                Text("Each profile keeps its own weight logs, goals, milestones, smoothing, and accent color.")
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }

    private func profileRow(_ item: UserProfile) -> some View {
        let isActive = item.id == activeProfile.id
        let itemAccent = item.accentTheme.primaryColor
        let sorted = item.sortedEntriesDescending
        let count = sorted.count
        let updatedStr: String = {
            guard let d = sorted.first?.date else { return "No logs yet" }
            if Calendar.current.isDateInToday(d) { return "Updated: Today" }
            if Calendar.current.isDateInYesterday(d) { return "Updated: Yesterday" }
            return "Updated: \(d.formatted(.dateTime.month(.abbreviated).day()))"
        }()

        return HStack(spacing: 12) {
            Button {
                onSwitchProfile(item)
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(itemAccent.opacity(0.18))
                            .frame(width: 40, height: 40)
                        Text(item.name.first.map { String($0).uppercased() } ?? "P")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(itemAccent)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(item.name)
                                .font(.body.weight(.bold))
                                .foregroundStyle(.white)
                            if isActive {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(itemAccent)
                            }
                            if HealthKitManager.shared.isLinked(to: item) {
                                HStack(spacing: 3) {
                                    Image(systemName: "heart.fill")
                                        .font(.system(size: 8))
                                    Text("Health")
                                        .font(.system(size: 9, weight: .bold))
                                }
                                .foregroundStyle(.pink)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.pink.opacity(0.16), in: Capsule())
                            }
                        }

                        Text("\(count) \(count == 1 ? "entry" : "entries") • \(updatedStr)")
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.secondaryText)
                    }

                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Inline pencil edit button
            Button {
                editingProfile = item
            } label: {
                Image(systemName: "pencil")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(itemAccent)
                    .frame(width: 32, height: 32)
                    .background(itemAccent.opacity(0.14), in: Circle())
            }
            .buttonStyle(.plain)

            // Delete button (only when >1 profile exists)
            if allProfiles.count > 1 {
                Button(role: .destructive) {
                    deleteProfile(item)
                } label: {
                    Image(systemName: "trash")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AmoledPalette.negativeRed)
                        .frame(width: 32, height: 32)
                        .background(AmoledPalette.negativeRed.opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AmoledPalette.cardSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(isActive ? itemAccent.opacity(0.5) : AmoledPalette.hairline, lineWidth: 1)
                )
        )
    }

    private func createProfile() {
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

    private func deleteProfile(_ target: UserProfile) {
        guard allProfiles.count > 1 else { return }
        if HealthKitManager.shared.isLinked(to: target) {
            HealthKitManager.shared.disconnect()
        }
        let wasActive = target.id == activeProfile.id
        let fallback = allProfiles.first(where: { $0.id != target.id })
        modelContext.delete(target)
        if wasActive, let fallback {
            fallback.isActive = true
            onSwitchProfile(fallback)
        }
        try? modelContext.save()
    }
}

#if DEBUG
#Preview {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(for: UserProfile.self, WeightEntry.self, configurations: config)
    let profile = UserProfile(name: "Primary", goalWeightKg: 78.0)
    container.mainContext.insert(profile)
    return EditProfileSheet(profile: profile)
        .modelContainer(container)
}
#endif
