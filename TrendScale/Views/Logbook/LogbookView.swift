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

    private static let monthTitleFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        return formatter
    }()

    /// Default: 1 consolidated entry per calendar day (earliest morning weigh-in).
    /// Toggleable in the `•••` menu to display all same-day weigh-ins.
    /// `entries` is already sorted descending by `ContentView`.
    private var visibleEntriesDescending: [WeightEntry] {
        guard !showAllSameDayEntries else { return entries }

        let cal = Calendar.current
        var earliestByDay: [Date: WeightEntry] = [:]
        earliestByDay.reserveCapacity(entries.count)
        for entry in entries {
            let day = cal.startOfDay(for: entry.date)
            // Because `entries` is descending, overwriting keeps the earliest weigh-in of that day.
            earliestByDay[day] = entry
        }
        return earliestByDay.values.sorted { $0.date > $1.date }
    }

    private func buildGroupedByMonth(using trendMap: [UUID: Double]) -> [LogbookMonthGroup] {
        let items = visibleEntriesDescending
        let calendar = Calendar.current

        var buckets: [String: (title: String, sortDate: Date, items: [WeightEntry])] = [:]

        for entry in items {
            let comps = calendar.dateComponents([.year, .month], from: entry.date)
            let key = "\(comps.year ?? 0)-\(String(format: "%02d", comps.month ?? 0))"
            if var existing = buckets[key] {
                existing.items.append(entry)
                buckets[key] = existing
            } else {
                let sortDate = calendar.date(from: comps) ?? entry.date
                buckets[key] = (Self.monthTitleFormatter.string(from: entry.date), sortDate, [entry])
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
                return LogbookMonthGroup(id: key, title: value.title, entries: value.items, monthChangeKg: change)
            }
    }

    var body: some View {
        let trendMap = summary.trendLookupByEntryId
        let groupedByMonth = buildGroupedByMonth(using: trendMap)

        NavigationStack {
            VStack(spacing: 0) {
                if groupedByMonth.isEmpty {
                    LogbookEmptyStateView(
                        accent: accent,
                        onLogWeightTap: onLogWeightTap,
                        onImportTap: { showingImporter = true }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    LogbookHeaderRow()

                    ScrollView {
                        LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                            ForEach(groupedByMonth) { group in
                                let isCollapsed = collapsedMonths.contains(group.id)
                                Section {
                                    if !isCollapsed {
                                        ForEach(group.entries) { entry in
                                            LogbookRowView(
                                                entry: entry,
                                                trendKg: trendMap[entry.id] ?? entry.weightKg,
                                                isLosingGoal: summary.isLosingGoal,
                                                unit: unit,
                                                accent: accent,
                                                onTap: { selectedEntry = entry },
                                                onDelete: { deleteEntry(entry) }
                                            )
                                            Divider()
                                                .overlay(AmoledPalette.hairline)
                                                .padding(.leading, 14)
                                        }
                                    }
                                } header: {
                                    LogbookMonthHeader(
                                        group: group,
                                        isCollapsed: isCollapsed,
                                        isLosingGoal: summary.isLosingGoal,
                                        unit: unit,
                                        accent: accent
                                    ) {
                                        withAnimation(.easeInOut(duration: 0.2)) {
                                            if isCollapsed {
                                                collapsedMonths.remove(group.id)
                                            } else {
                                                collapsedMonths.insert(group.id)
                                            }
                                        }
                                    }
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
                    Button {
                        showingAchievements = true
                    } label: {
                        Image(systemName: "trophy.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AmoledPalette.warningAmber)
                    }
                    .accessibilityLabel("Achievements and Badges")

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
                            let csvDoc = CSVService.generateExportDocument(profile: profile, trendLookup: trendMap)
                            ShareLink(
                                item: csvDoc,
                                preview: SharePreview(csvDoc.filename, image: Image(systemName: "doc.text"))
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
                    achievementSummary: AchievementEngine.evaluate(
                        profile: profile,
                        summary: summary,
                        entries: entries
                    ),
                    accent: accent
                )
            }
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: [.commaSeparatedText, .plainText],
                allowsMultipleSelection: false
            ) { result in
                if let alert = CSVService.importFromFileResult(result, into: profile, context: modelContext) {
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
        }
    }

    private func deleteEntry(_ entry: WeightEntry) {
        let ownerProfile = profile
        let healthId = entry.appleHealthId
        modelContext.delete(entry)
        try? modelContext.save()
        Task {
            await HealthKitManager.shared.deleteEntryFromAppleHealth(appleHealthId: healthId, for: ownerProfile)
        }
        WidgetSnapshotSync.publish(for: profile)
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
