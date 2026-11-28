import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct LogbookView: View {
    @Environment(\.modelContext) private var modelContext

    let profile: UserProfile
    let entries: [WeightEntry]
    let summary: TrendSummary
    let onLogWeightTap: () -> Void

    @State private var selectedEntry: WeightEntry? = nil
    @State private var showingAchievements: Bool = false
    @State private var showAllSameDayEntries: Bool = false
    @State private var collapsedMonths: Set<String> = []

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

    private var achievementSummary: AchievementSummary {
        AchievementEngine.evaluate(profile: profile, summary: summary, entries: entries)
    }

    /// Default: 1 consolidated entry per calendar day (earliest morning weigh-in).
    /// Toggleable in the `•••` menu to display all same-day weigh-ins.
    private var visibleEntriesDescending: [WeightEntry] {
        let sortedDesc = entries.sorted { $0.date > $1.date }
        guard !showAllSameDayEntries else { return sortedDesc }

        let cal = Calendar.current
        var earliestByDay: [Date: WeightEntry] = [:]
        for entry in entries {
            let day = cal.startOfDay(for: entry.date)
            if let existing = earliestByDay[day] {
                if entry.date < existing.date {
                    earliestByDay[day] = entry
                }
            } else {
                earliestByDay[day] = entry
            }
        }
        return earliestByDay.values.sorted { $0.date > $1.date }
    }

    private var groupedByMonth: [MonthGroup] {
        let items = visibleEntriesDescending
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"

        var buckets: [String: (title: String, sortDate: Date, items: [WeightEntry])] = [:]

        for entry in items {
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

    /// Treats legacy auto-generated `"Synced via ..."` strings as empty so the amber Note icon
    /// only appears when the entry has an actual user note.
    private func userNote(for entry: WeightEntry) -> String {
        let trimmed = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("Synced via ") { return "" }
        return trimmed
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if groupedByMonth.isEmpty {
                    emptyLogbookView
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    // Fixed Pinned 5-Column Table Header directly beneath top nav bar
                    pinnedFiveColumnHeader

                    // Scrollable Logbook with Sticky Collapsible Month Headers
                    ScrollView {
                        LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                            ForEach(groupedByMonth) { group in
                                let isCollapsed = collapsedMonths.contains(group.id)
                                Section {
                                    if !isCollapsed {
                                        ForEach(group.entries) { entry in
                                            tabularRow(entry)
                                            Divider()
                                                .overlay(AmoledPalette.hairline)
                                                .padding(.leading, 14)
                                        }
                                    }
                                } header: {
                                    stickyMonthHeader(group: group, isCollapsed: isCollapsed)
                                }
                            }
                        }
                        .padding(.bottom, 90)
                    }
                }
            }
            .background(AmoledPalette.background.ignoresSafeArea())
            .navigationTitle("Logbook")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    // Trophy -> Achievements & Badges Sheet
                    Button {
                        showingAchievements = true
                    } label: {
                        Image(systemName: "trophy.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AmoledPalette.warningAmber)
                    }
                    .accessibilityLabel("Achievements and Badges")

                    // ••• Menu (1/day vs All toggle, CSV Export/Import, Expand/Collapse)
                    Menu {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showAllSameDayEntries.toggle()
                            }
                        } label: {
                            Label(
                                showAllSameDayEntries ? "Consolidate to 1 Entry / Day" : "Show All Same-Day Weigh-Ins",
                                systemImage: showAllSameDayEntries ? "calendar.day.timeline.left" : "list.bullet.indent"
                            )
                        }

                        Divider()

                        if !groupedByMonth.isEmpty {
                            ShareLink(
                                item: exportDocument,
                                preview: SharePreview(exportDocument.filename, image: Image(systemName: "doc.text"))
                            ) {
                                Label("Export CSV", systemImage: "square.and.arrow.up")
                            }
                        }

                        Button {
                            showingImporter = true
                        } label: {
                            Label("Import CSV", systemImage: "square.and.arrow.down")
                        }

                        if !groupedByMonth.isEmpty {
                            Divider()
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    collapsedMonths.removeAll()
                                }
                            } label: {
                                Label("Expand All Months", systemImage: "chevron.down.circle")
                            }
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    collapsedMonths = Set(groupedByMonth.map(\.id))
                                }
                            } label: {
                                Label("Collapse All Months", systemImage: "chevron.right.circle")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AmoledPalette.secondaryText)
                    }

                    // Primary + Log Weight button
                    Button(action: onLogWeightTap) {
                        Image(systemName: "plus")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.black)
                            .frame(width: 28, height: 28)
                            .background(accent, in: Circle())
                    }
                }
            }
            .sheet(item: $selectedEntry) { entry in
                EntryDetailSheet(
                    profile: profile,
                    entry: entry,
                    trendWeightKgAtDate: trendMap[entry.id] ?? entry.weightKg,
                    isLosingGoal: summary.isLosingGoal
                )
            }
            .sheet(isPresented: $showingAchievements) {
                AchievementsView(
                    achievementSummary: achievementSummary,
                    accent: accent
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

    // MARK: - Fixed Pinned 5-Column Header

    private var pinnedFiveColumnHeader: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("DATE")
                    .lineLimit(1)
                    .frame(width: 56, alignment: .leading)

                Text("WEIGHT")
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .trailing)

                Text("CHANGE")
                    .lineLimit(1)
                    .frame(width: 72, alignment: .trailing)

                Text("TREND")
                    .lineLimit(1)
                    .frame(width: 72, alignment: .trailing)

                Text("NOTE")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(width: 40, alignment: .center)
            }
            .font(.system(size: 10, weight: .bold))
            .tracking(0.6)
            .foregroundStyle(AmoledPalette.mutedText)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(AmoledPalette.background)

            Divider().overlay(AmoledPalette.hairline)
        }
    }

    // MARK: - Sticky Collapsible Month Header

    private func stickyMonthHeader(group: MonthGroup, isCollapsed: Bool) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                if isCollapsed {
                    collapsedMonths.remove(group.id)
                } else {
                    collapsedMonths.insert(group.id)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(group.title.uppercased())
                    .font(.caption.weight(.bold))
                    .tracking(0.6)
                    .foregroundStyle(.white)

                Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(accent)

                Spacer()

                if let change = group.monthChangeKg {
                    let favorable = summary.isLosingGoal ? change <= 0 : change >= 0
                    Text(unit.formatDelta(change, includeUnit: true, decimals: 1))
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(favorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed)
                    Text("•")
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.mutedText)
                }

                Text("\(group.entries.count) \(group.entries.count == 1 ? "log" : "logs")")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AmoledPalette.secondaryText)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(AmoledPalette.elevatedSurface)
            .overlay(alignment: .bottom) {
                Divider().overlay(AmoledPalette.hairline)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Clean 5-Column Tabular Row

    private func tabularRow(_ entry: WeightEntry) -> some View {
        let trendKg = trendMap[entry.id] ?? entry.weightKg
        let deltaKg = entry.weightKg - trendKg
        let isFavorable = summary.isLosingGoal ? deltaKg <= 0 : deltaKg >= 0
        let hasNote = !userNote(for: entry).isEmpty

        return Button {
            selectedEntry = entry
        } label: {
            HStack(spacing: 6) {
                // 1. DATE: compact "27 Fri"
                HStack(spacing: 4) {
                    Text(entry.date.formatted(.dateTime.day(.twoDigits)))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                    Text(entry.date.formatted(.dateTime.weekday(.abbreviated)))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AmoledPalette.mutedText)
                }
                .frame(width: 56, alignment: .leading)

                // 2. WEIGHT: tabular digits
                Text(unit.format(entry.weightKg, includeUnit: true, decimals: 1))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity, alignment: .trailing)

                // 3. CHANGE: green/red delta pill
                HStack {
                    Spacer(minLength: 0)
                    Text(unit.formatDelta(deltaKg, includeUnit: true, decimals: 1))
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(isFavorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            (isFavorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed).opacity(0.15),
                            in: Capsule()
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(width: 72, alignment: .trailing)

                // 4. TREND: soft accent smoothed weight
                Text(unit.format(trendKg, includeUnit: true, decimals: 1))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(accent.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(width: 72, alignment: .trailing)

                // 5. NOTE: amber note icon ONLY when non-empty
                Group {
                    if hasNote {
                        Image(systemName: "doc.text.fill")
                            .font(.caption)
                            .foregroundStyle(AmoledPalette.warningAmber)
                    } else {
                        Color.clear
                            .frame(width: 12, height: 12)
                    }
                }
                .frame(width: 40, alignment: .center)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(AmoledPalette.background)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                selectedEntry = entry
            } label: {
                Label("Edit Weight & Note", systemImage: "pencil")
            }

            Button(role: .destructive) {
                deleteEntry(entry)
            } label: {
                Label("Delete Entry", systemImage: "trash")
            }
        }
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
    let profile = UserProfile(name: "Fadi", goalWeightKg: 78.0)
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
