import SwiftUI
import SwiftData

/// Quick "+ Log Weight" and "Edit Entry" sheet featuring an iOS dual-wheel weight picker
/// and an unbounded past/present date picker (`in: ...Date()`).
struct LogWeightSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let profile: UserProfile
    let editingEntry: WeightEntry?
    let suggestedWeightKg: Double

    @State private var wholeValue: Int = 80
    @State private var decimalValue: Int = 0
    @State private var stoneWhole: Int = 12
    @State private var stonePoundsWhole: Int = 8
    @State private var stonePoundsTenth: Int = 0

    @State private var selectedDate: Date = Date()
    @State private var note: String = ""
    @State private var didInitialize = false

    private var unit: WeightUnit { profile.weightUnit }
    private var accent: Color { profile.accentTheme.primaryColor }

    private var wholeRange: ClosedRange<Int> {
        switch unit {
        case .kg: return 25...300
        case .lbs: return 55...660
        case .st: return 4...47
        }
    }

    private var computedWeightKg: Double {
        switch unit {
        case .kg:
            return Double(wholeValue) + Double(decimalValue) / 10.0
        case .lbs:
            let lbs = Double(wholeValue) + Double(decimalValue) / 10.0
            return unit.toKg(lbs)
        case .st:
            let remLbs = Double(stonePoundsWhole) + Double(stonePoundsTenth) / 10.0
            return WeightUnit.stonesAndPoundsToKg(stones: stoneWhole, pounds: remLbs)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AmoledPalette.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 20) {
                        // Live weight preview header
                        VStack(spacing: 4) {
                            Text(editingEntry == nil ? "NEW WEIGH-IN" : "EDIT WEIGH-IN")
                                .font(.caption2.weight(.bold))
                                .tracking(1.2)
                                .foregroundStyle(AmoledPalette.secondaryText)

                            Text(unit.format(computedWeightKg, includeUnit: true, decimals: 1))
                                .font(.system(size: 40, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(accent)
                        }
                        .padding(.top, 8)

                        // Dual-Wheel Weight Picker
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Scale Weight")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AmoledPalette.secondaryText)

                            weightWheelPicker
                                .frame(height: 170)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(AmoledPalette.elevatedSurface)
                                )
                        }
                        .amoledCard()

                        // Unbounded Past/Present Date Picker (in: ...Date())
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Label("Date & Time", systemImage: "calendar.clock")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AmoledPalette.secondaryText)
                                Spacer()
                                Button("Now") {
                                    selectedDate = Date()
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(accent)
                            }

                            DatePicker(
                                "Weigh-in Date",
                                selection: $selectedDate,
                                in: ...Date(),
                                displayedComponents: [.date, .hourAndMinute]
                            )
                            .datePickerStyle(.compact)
                            .labelsHidden()
                            .tint(accent)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .amoledCard()

                        // Optional Note
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Note (Optional)", systemImage: "note.text")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AmoledPalette.secondaryText)

                            TextField("Morning fasted, post-run, salty dinner...", text: $note, axis: .vertical)
                                .lineLimit(2...4)
                                .textFieldStyle(.plain)
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(AmoledPalette.elevatedSurface)
                                )
                                .foregroundStyle(AmoledPalette.primaryText)
                        }
                        .amoledCard()

                        if let existing = editingEntry {
                            Button(role: .destructive) {
                                let healthId = existing.appleHealthId
                                let ownerProfile = profile
                                modelContext.delete(existing)
                                try? modelContext.save()
                                Task {
                                    await HealthKitManager.shared.deleteEntryFromAppleHealth(appleHealthId: healthId, for: ownerProfile)
                                }
                                WidgetSnapshotSync.publish(for: profile)
                                dismiss()
                            } label: {
                                Label("Delete Entry", systemImage: "trash")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(AmoledPalette.negativeRed.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .foregroundStyle(AmoledPalette.negativeRed)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
            }
            .navigationTitle(editingEntry == nil ? "Log Weight" : "Edit Weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(AmoledPalette.secondaryText)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveEntry() }
                        .fontWeight(.bold)
                        .foregroundStyle(accent)
                }
            }
            .onAppear {
                guard !didInitialize else { return }
                didInitialize = true
                configureInitialValues()
            }
        }
    }

    @ViewBuilder
    private var weightWheelPicker: some View {
        switch unit {
        case .kg, .lbs:
            HStack(spacing: 0) {
                Picker("Whole", selection: $wholeValue) {
                    ForEach(wholeRange, id: \.self) { val in
                        Text("\(val)")
                            .font(.title2.weight(.semibold).monospacedDigit())
                            .tag(val)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
                .clipped()

                Text(".")
                    .font(.title.weight(.bold))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 2)

                Picker("Decimal", selection: $decimalValue) {
                    ForEach(0...9, id: \.self) { dec in
                        Text("\(dec)")
                            .font(.title2.weight(.semibold).monospacedDigit())
                            .tag(dec)
                    }
                }
                .pickerStyle(.wheel)
                .frame(width: 84)
                .clipped()

                Text(unit.symbol)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(AmoledPalette.secondaryText)
                    .padding(.trailing, 16)
            }

        case .st:
            HStack(spacing: 0) {
                Picker("Stones", selection: $stoneWhole) {
                    ForEach(4...47, id: \.self) { st in
                        Text("\(st) st")
                            .font(.title3.weight(.semibold).monospacedDigit())
                            .tag(st)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
                .clipped()

                Picker("Pounds", selection: $stonePoundsWhole) {
                    ForEach(0...13, id: \.self) { lb in
                        Text("\(lb)")
                            .font(.title3.weight(.semibold).monospacedDigit())
                            .tag(lb)
                    }
                }
                .pickerStyle(.wheel)
                .frame(width: 72)
                .clipped()

                Text(".")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(accent)

                Picker("Tenth", selection: $stonePoundsTenth) {
                    ForEach(0...9, id: \.self) { dec in
                        Text("\(dec) lb")
                            .font(.title3.weight(.semibold).monospacedDigit())
                            .tag(dec)
                    }
                }
                .pickerStyle(.wheel)
                .frame(width: 88)
                .clipped()
            }
        }
    }

    private func configureInitialValues() {
        let initialKg = editingEntry?.weightKg ?? suggestedWeightKg
        selectedDate = editingEntry?.date ?? Date()
        note = editingEntry?.note ?? ""

        switch unit {
        case .kg:
            let roundedTenths = Int((initialKg * 10.0).rounded())
            wholeValue = min(wholeRange.upperBound, max(wholeRange.lowerBound, roundedTenths / 10))
            decimalValue = abs(roundedTenths % 10)
        case .lbs:
            let lbs = initialKg * WeightUnit.lbsPerKg
            let roundedTenths = Int((lbs * 10.0).rounded())
            wholeValue = min(wholeRange.upperBound, max(wholeRange.lowerBound, roundedTenths / 10))
            decimalValue = abs(roundedTenths % 10)
        case .st:
            let (st, remLbs) = WeightUnit.kgToStonesAndPounds(initialKg)
            let roundedTenths = Int((remLbs * 10.0).rounded())
            if roundedTenths >= 140 {
                stoneWhole = min(47, max(4, st + 1))
                stonePoundsWhole = 0
                stonePoundsTenth = 0
            } else {
                stoneWhole = min(47, max(4, st))
                stonePoundsWhole = roundedTenths / 10
                stonePoundsTenth = roundedTenths % 10
            }
        }
    }

    private func saveEntry() {
        let kg = computedWeightKg
        let syncedEntry: WeightEntry
        let previousHealthId: String?

        if let existing = editingEntry {
            previousHealthId = existing.appleHealthId
            existing.weightKg = kg
            existing.date = selectedDate
            existing.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
            existing.updatedAt = Date()
            syncedEntry = existing
        } else {
            previousHealthId = nil
            let newEntry = WeightEntry(
                weightKg: kg,
                date: selectedDate,
                note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                source: "manual",
                profile: profile
            )
            modelContext.insert(newEntry)
            var currentEntries = profile.entries ?? []
            currentEntries.append(newEntry)
            profile.entries = currentEntries
            syncedEntry = newEntry
        }

        try? modelContext.save()
        WidgetSnapshotSync.publish(for: profile)

        let contextRef = modelContext
        let ownerProfile = profile
        Task {
            await HealthKitManager.shared.syncEntryToAppleHealth(syncedEntry, for: ownerProfile, previousAppleHealthId: previousHealthId)
            try? contextRef.save()
        }

        dismiss()
    }
}

#if DEBUG
#Preview {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(for: UserProfile.self, WeightEntry.self, configurations: config)
    let profile = UserProfile(name: "Preview", goalWeightKg: 75.0)
    container.mainContext.insert(profile)
    return LogWeightSheet(profile: profile, editingEntry: nil, suggestedWeightKg: 82.4)
        .modelContainer(container)
}
#endif
