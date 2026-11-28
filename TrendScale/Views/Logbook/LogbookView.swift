import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct LogbookView: View {
    @Environment(\.modelContext) private var modelContext

    let profile: UserProfile
    let entries: [WeightEntry]
    let summary: TrendSummary
    let onLogWeightTap: () -> Void

    @State private var editingEntry: WeightEntry? = nil
    @State private var showingImporter: Bool = false
    @State private var importAlertTitle: String = ""
    @State private var importAlertMessage: String = ""
    @State private var showingImportAlert: Bool = false

    private var unit: WeightUnit { profile.weightUnit }
    private var accent: Color { profile.accentTheme.primaryColor }

    private struct MonthGroup: Identifiable {
        let id: String
        let title: String
        let entries: [WeightEntry]
        let monthChangeKg: Double?
    }

    private var trendMap: [UUID: Double] {
        summary.trendLookupByEntryId
    }

    private var groupedByMonth: [MonthGroup] {
        let sortedEntries = entries.sorted { $0.date > $1.date }
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"

        var buckets: [String: (title: String, sortDate: Date, items: [WeightEntry])] = [:]

        for entry in sortedEntries {
            let comps = calendar.dateComponents([.year, .month], from: entry.date)
            let key = "\(comps.year ?? 0)-\(String(format: "%02d", comps.month ?? 0))"
            if var existing = buckets[key] {
                existing.items.append(entry)
                buckets[key] = existing
            } else {
                let sortDate = calendar.date(from: comps) ?? entry.date
                buckets[key] = (formatter.string(from: entry.date), sortDate, [entry])
            }
        }

        return buckets
            .sorted { $0.value.sortDate > $1.value.sortDate }
            .map { key, value in
                let newest = value.items.first
                let oldest = value.items.last
                let change: Double? = {
                    guard let n = newest, let o = oldest, n.id != o.id else { return nil }
                    let nTrend = trendMap[n.id] ?? n.weightKg
                    let oTrend = trendMap[o.id] ?? o.weightKg
                    return nTrend - oTrend
                }()
                return MonthGroup(id: key, title: value.title, entries: value.items, monthChangeKg: change)
            }
    }

    private var exportDocument: WeightCSVDocument {
        CSVService.generateExportDocument(profile: profile, trendLookup: trendMap)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AmoledPalette.background.ignoresSafeArea()

                if groupedByMonth.isEmpty {
                    emptyLogbookView
                } else {
                    List {
                        ForEach(groupedByMonth) { group in
                            Section {
                                ForEach(group.entries) { entry in
                                    logbookRow(entry)
                                        .listRowBackground(AmoledPalette.cardSurface)
                                        .listRowSeparatorTint(AmoledPalette.hairline)
                                        .contentShape(Rectangle())
                                        .onTapGesture {
                                            editingEntry = entry
                                        }
                                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                            Button(role: .destructive) {
                                                deleteEntry(entry)
                                            } label: {
                                                Label("Delete", systemImage: "trash")
                                            }
                                        }
                                }
                            } header: {
                                HStack {
                                    Text(group.title.uppercased())
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(AmoledPalette.secondaryText)
                                    Spacer()
                                    if let change = group.monthChangeKg {
                                        let favorable = summary.isLosingGoal ? change <= 0 : change >= 0
                                        Text(unit.formatDelta(change, includeUnit: true, decimals: 1))
                                            .font(.caption.weight(.bold).monospacedDigit())
                                            .foregroundStyle(favorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed)
                                    }
                                    Text("(\(group.entries.count))")
                                        .font(.caption2)
                                        .foregroundStyle(AmoledPalette.mutedText)
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Logbook")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    ShareLink(
                        item: exportDocument,
                        preview: SharePreview(exportDocument.filename, image: Image(systemName: "doc.text"))
                    ) {
                        Image(systemName: "square.and.arrow.up")
                            .foregroundStyle(accent)
                    }
                    .disabled(groupedByMonth.isEmpty)

                    Button {
                        showingImporter = true
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                            .foregroundStyle(accent)
                    }

                    Button(action: onLogWeightTap) {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(accent)
                    }
                }
            }
            .sheet(item: $editingEntry) { entry in
                LogWeightSheet(
                    profile: profile,
                    editingEntry: entry,
                    suggestedWeightKg: entry.weightKg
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
        }
    }

    private func logbookRow(_ entry: WeightEntry) -> some View {
        let trendKg = trendMap[entry.id] ?? entry.weightKg
        let deltaKg = entry.weightKg - trendKg
        let isFavorable = summary.isLosingGoal ? deltaKg <= 0 : deltaKg >= 0

        return HStack(spacing: 12) {
            // Date badge
            VStack(spacing: 2) {
                Text(entry.date.formatted(.dateTime.day()))
                    .font(.headline.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
                Text(entry.date.formatted(.dateTime.weekday(.abbreviated)))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(AmoledPalette.mutedText)
            }
            .frame(width: 40, height: 42)
            .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            // Main info
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(unit.format(entry.weightKg, includeUnit: true, decimals: 1))
                        .font(.body.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)

                    Text(unit.formatDelta(deltaKg, includeUnit: true, decimals: 1))
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(isFavorable ? AmoledPalette.positiveGreen : AmoledPalette.warningAmber)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            (isFavorable ? AmoledPalette.positiveGreen : AmoledPalette.warningAmber).opacity(0.14),
                            in: Capsule()
                        )
                }

                HStack(spacing: 6) {
                    Text("Trend \(unit.format(trendKg, includeUnit: true, decimals: 1))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(accent)

                    Text("•")
                        .font(.caption)
                        .foregroundStyle(AmoledPalette.mutedText)

                    Text(entry.date.formatted(.dateTime.hour().minute()))
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.mutedText)
                }

                if !entry.note.isEmpty {
                    Text(entry.note)
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.secondaryText)
                        .lineLimit(2)
                }
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AmoledPalette.mutedText)
        }
        .padding(.vertical, 4)
    }

    private var emptyLogbookView: some View {
        VStack(spacing: 14) {
            Image(systemName: "list.bullet.rectangle.portrait")
                .font(.system(size: 40))
                .foregroundStyle(accent)

            Text("Your Logbook is Empty")
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)

            Text("Tap + to record a weigh-in or import existing history from Fasty or Happy Scale CSV files.")
                .font(.caption)
                .foregroundStyle(AmoledPalette.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)

            HStack(spacing: 12) {
                Button(action: onLogWeightTap) {
                    Text("+ Log Weight")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(accent, in: Capsule())
                }

                Button {
                    showingImporter = true
                } label: {
                    Label("Import CSV", systemImage: "square.and.arrow.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(accent.opacity(0.15), in: Capsule())
                }
            }
        }
    }

    private func deleteEntry(_ entry: WeightEntry) {
        let ownerProfile = profile
        Task {
            await HealthKitManager.shared.deleteEntryFromAppleHealth(entry, for: ownerProfile)
        }
        modelContext.delete(entry)
        try? modelContext.save()
        WidgetSnapshotSync.publish(for: profile)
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
                let parsed = CSVService.parseCSV(rawText, fallbackUnit: profile.weightUnit)
                let dedup = CSVService.deduplicate(rows: parsed.rows, existingEntries: profile.entries ?? [])

                var profileEntries = profile.entries ?? []
                for row in dedup.uniqueRows {
                    let entry = WeightEntry(
                        weightKg: row.weightKg,
                        date: row.date,
                        note: row.note,
                        appleHealthId: row.appleHealthId,
                        source: row.source,
                        profile: profile
                    )
                    modelContext.insert(entry)
                    profileEntries.append(entry)
                }
                profile.entries = profileEntries
                try modelContext.save()
                WidgetSnapshotSync.publish(for: profile)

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
    let profile = UserProfile(name: "Alex", goalWeightKg: 78.0)
    container.mainContext.insert(profile)
    SampleDataSeeder.seedSampleEntries(for: profile, context: container.mainContext)
    let summary = TrendEngine.analyze(profile: profile)
    return LogbookView(
        profile: profile,
        entries: profile.sortedEntriesDescending,
        summary: summary,
        onLogWeightTap: {}
    )
        .modelContainer(container)
        .preferredColorScheme(.dark)
}
#endif
