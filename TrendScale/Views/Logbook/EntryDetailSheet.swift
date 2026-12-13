import SwiftUI
import SwiftData

/// Clean bottom sheet opened when tapping any Logbook row: displays Trend Weight & Variance Delta
/// on that date, dual-wheel weight editor, unbounded past/present DatePicker, editable Note field,
/// and Save / Delete actions that immediately sync SwiftData, widgets, and HealthKit.
struct EntryDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let profile: UserProfile
    let entry: WeightEntry
    let trendWeightKgAtDate: Double
    let isLosingGoal: Bool

    @State private var wholeValue: Int = 80
    @State private var decimalValue: Int = 0
    @State private var stoneWhole: Int = 12
    @State private var stonePoundsWhole: Int = 8
    @State private var stonePoundsTenth: Int = 0

    @State private var selectedDate: Date = Date()
    @State private var noteText: String = ""
    @State private var didInitialize: Bool = false

    private var unit: WeightUnit { profile.weightUnit }
    private var accent: Color { profile.accentTheme.primaryColor }

    private var wholeRange: ClosedRange<Int> {
        switch unit {
        case .kg: return 25...300
        case .lbs: return 55...660
        case .st: return 4...47
        }
    }

    private var editedWeightKg: Double {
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

    private var liveVarianceDeltaKg: Double {
        editedWeightKg - trendWeightKgAtDate
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Trend Weight & Variance Delta Readout Card
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("RECORDED")
                                .font(.system(size: 9, weight: .bold))
                                .tracking(0.9)
                                .foregroundStyle(AmoledPalette.mutedText)
                            Text(unit.format(editedWeightKg, includeUnit: true, decimals: 1))
                                .font(.title3.weight(.bold).monospacedDigit())
                                .foregroundStyle(AmoledPalette.primaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        VStack(alignment: .center, spacing: 3) {
                            Text("TREND")
                                .font(.system(size: 9, weight: .bold))
                                .tracking(0.9)
                                .foregroundStyle(AmoledPalette.mutedText)
                            Text(unit.format(trendWeightKgAtDate, includeUnit: true, decimals: 1))
                                .font(.title3.weight(.bold).monospacedDigit())
                                .foregroundStyle(accent)
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)
                        }
                        .frame(maxWidth: .infinity)

                        let fav = isLosingGoal ? liveVarianceDeltaKg <= 0 : liveVarianceDeltaKg >= 0
                        VStack(alignment: .trailing, spacing: 3) {
                            Text("VARIANCE")
                                .font(.system(size: 9, weight: .bold))
                                .tracking(0.9)
                                .foregroundStyle(AmoledPalette.mutedText)
                            Text(unit.formatDelta(liveVarianceDeltaKg, includeUnit: true, decimals: 1))
                                .font(.subheadline.weight(.bold).monospacedDigit())
                                .foregroundStyle(fav ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    (fav ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed).opacity(0.16),
                                    in: Capsule()
                                )
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .amoledCard(padding: 14, cornerRadius: 18)

                    // Recorded Weight Dual-Wheel Picker
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Recorded Weight")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AmoledPalette.secondaryText)

                        weightWheelPicker
                            .frame(height: 156)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(AmoledPalette.elevatedSurface)
                            )
                    }
                    .amoledCard()

                    // Entry Date Picker
                    HStack {
                        Label("Entry Date", systemImage: "calendar")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AmoledPalette.primaryText)
                        Spacer()
                        DatePicker(
                            "Entry Date",
                            selection: $selectedDate,
                            in: ...Date(),
                            displayedComponents: [.date, .hourAndMinute]
                        )
                        .labelsHidden()
                        .tint(accent)
                    }
                    .amoledCard(padding: 14)

                    // Editable Note Field
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label("Note", systemImage: "doc.text.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AmoledPalette.warningAmber)
                            Spacer()
                            if !noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Button("Clear") {
                                    noteText = ""
                                }
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(AmoledPalette.secondaryText)
                            }
                        }

                        TextField("Add a note (e.g., morning fasted, salty dinner, post-run)...", text: $noteText, axis: .vertical)
                            .lineLimit(3...5)
                            .textFieldStyle(.plain)
                            .font(.subheadline)
                            .foregroundStyle(AmoledPalette.primaryText)
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(AmoledPalette.elevatedSurface)
                            )
                    }
                    .amoledCard()

                    // Save & Delete Actions
                    VStack(spacing: 10) {
                        Button {
                            saveChanges()
                        } label: {
                            Text("Save Changes")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }

                        Button(role: .destructive) {
                            deleteEntry()
                        } label: {
                            Label("Delete Entry", systemImage: "trash")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(AmoledPalette.negativeRed.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .foregroundStyle(AmoledPalette.negativeRed)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(AmoledPalette.background.ignoresSafeArea())
            .navigationTitle("Entry Details")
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
                }
            }
            .onAppear {
                guard !didInitialize else { return }
                didInitialize = true
                configureInitialValues()
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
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
                .frame(width: 82)
                .clipped()

                Text(unit.symbol)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(AmoledPalette.secondaryText)
                    .padding(.trailing, 14)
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
                .frame(width: 70)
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
                .frame(width: 84)
                .clipped()
            }
        }
    }

    private func configureInitialValues() {
        selectedDate = entry.date
        // Strip legacy auto-generated "Synced via ..." source notes so user starts with a clean note box
        let trimmedNote = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
        noteText = trimmedNote.hasPrefix("Synced via ") ? "" : trimmedNote

        switch unit {
        case .kg:
            let tenths = Int((entry.weightKg * 10.0).rounded())
            wholeValue = min(wholeRange.upperBound, max(wholeRange.lowerBound, tenths / 10))
            decimalValue = abs(tenths % 10)
        case .lbs:
            let lbs = entry.weightKg * WeightUnit.lbsPerKg
            let tenths = Int((lbs * 10.0).rounded())
            wholeValue = min(wholeRange.upperBound, max(wholeRange.lowerBound, tenths / 10))
            decimalValue = abs(tenths % 10)
        case .st:
            let (st, remLbs) = WeightUnit.kgToStonesAndPounds(entry.weightKg)
            let tenths = Int((remLbs * 10.0).rounded())
            if tenths >= 140 {
                stoneWhole = min(47, max(4, st + 1))
                stonePoundsWhole = 0
                stonePoundsTenth = 0
            } else {
                stoneWhole = min(47, max(4, st))
                stonePoundsWhole = tenths / 10
                stonePoundsTenth = tenths % 10
            }
        }
    }

    private func saveChanges() {
        let previousHealthId = entry.appleHealthId
        entry.weightKg = editedWeightKg
        entry.date = selectedDate
        entry.note = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.updatedAt = Date()

        try? modelContext.save()
        WidgetSnapshotSync.publish(for: profile)

        let ctx = modelContext
        let owner = profile
        let targetEntry = entry
        Task {
            await HealthKitManager.shared.syncEntryToAppleHealth(targetEntry, for: owner, previousAppleHealthId: previousHealthId)
            try? ctx.save()
        }

        dismiss()
    }

    private func deleteEntry() {
        let owner = profile
        let healthId = entry.appleHealthId
        modelContext.delete(entry)
        try? modelContext.save()
        Task {
            await HealthKitManager.shared.deleteEntryFromAppleHealth(appleHealthId: healthId, for: owner)
        }
        WidgetSnapshotSync.publish(for: profile)
        dismiss()
    }
}

#if DEBUG
#Preview {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(for: UserProfile.self, WeightEntry.self, configurations: config)
    let profile = UserProfile(name: "Fadi", goalWeightKg: 78.0)
    container.mainContext.insert(profile)
    let entry = WeightEntry(weightKg: 93.9, date: Date(), note: "Morning fasted", profile: profile)
    container.mainContext.insert(entry)
    return EntryDetailSheet(profile: profile, entry: entry, trendWeightKgAtDate: 94.8, isLosingGoal: true)
        .modelContainer(container)
}
#endif
