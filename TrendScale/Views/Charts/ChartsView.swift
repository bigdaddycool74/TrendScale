import SwiftUI
import SwiftData

struct ChartsView: View {
    let profile: UserProfile
    let summary: TrendSummary
    let onLogWeightTap: () -> Void

    @State private var timeframe: ChartTimeframe = .d90
    @State private var rawSelectedDate: Date? = nil
    @State private var showVarianceBand: Bool = true
    @State private var showReferenceLines: Bool = true

    // Monthly Analytics State
    @State private var selectedMonthStart: Date = TrendEngine.monthStart(for: Date())
    @State private var didInitSelectedMonth: Bool = false
    @State private var selectedBarKey: String? = nil

    private var unit: WeightUnit { profile.weightUnit }
    private var accent: Color { profile.accentTheme.primaryColor }
    private var allMonthlyMetrics: [MonthlyMetrics] { summary.monthlyMetrics }

    private var activeMonthIndex: Int? {
        guard !allMonthlyMetrics.isEmpty else { return nil }
        let targetKey = TrendEngine.monthKey(for: selectedMonthStart)
        if let exact = allMonthlyMetrics.firstIndex(where: { $0.id == targetKey }) {
            return exact
        }
        return allMonthlyMetrics.count - 1
    }

    private var activeMonthMetrics: MonthlyMetrics? {
        guard let idx = activeMonthIndex else { return nil }
        return allMonthlyMetrics[idx]
    }

    private var priorMonthMetrics: MonthlyMetrics? {
        guard let idx = activeMonthIndex, idx > 0 else { return nil }
        return allMonthlyMetrics[idx - 1]
    }

    /// 4–6 month window for the Monthly Weight Loss Comparison Bar Chart, always including the selected month.
    private var comparisonBarMonths: [MonthlyMetrics] {
        let all = allMonthlyMetrics
        guard all.count > 6, let idx = activeMonthIndex else { return all }
        let end = min(all.count, max(6, idx + 2))
        let start = max(0, end - 6)
        return Array(all[start..<end])
    }

    // MARK: - Filtered Chart Points & Y-Domain

    private var filteredPoints: [TrendPoint] {
        if timeframe == .monthly {
            return activeMonthMetrics?.points ?? []
        }

        let source = summary.allPoints
        guard let days = timeframe.days, let latestDate = source.last?.date else {
            return source
        }
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: latestDate)
            ?? latestDate.addingTimeInterval(-Double(days) * 86400)
        let subset = source.filter { $0.date >= cutoff }
        return subset.count >= 2 ? subset : source
    }

    private var varianceSegments: [VarianceSegmentPoint] {
        guard showVarianceBand else { return [] }
        return TrendEngine.buildVarianceSegments(points: filteredPoints, isLosingGoal: summary.isLosingGoal)
    }

    private var selectedPoint: TrendPoint? {
        guard let target = rawSelectedDate, !filteredPoints.isEmpty else { return nil }
        return filteredPoints.min(by: {
            abs($0.date.timeIntervalSince(target)) < abs($1.date.timeIntervalSince(target))
        })
    }

    private var yDomain: ClosedRange<Double> {
        var values: [Double] = []
        values.reserveCapacity(filteredPoints.count * 3 + 2)
        for pt in filteredPoints {
            values.append(unit.chartValue(fromKg: pt.rawWeightKg))
            values.append(unit.chartValue(fromKg: pt.trendWeightKg))
        }
        if showVarianceBand {
            for seg in varianceSegments {
                values.append(unit.chartValue(fromKg: seg.baselineKg))
            }
        }
        if showReferenceLines {
            if let nextM = summary.nextMilestone {
                let mVal = unit.chartValue(fromKg: nextM.targetWeightKg)
                if let minV = values.min(), let maxV = values.max() {
                    let span = max(2.0, maxV - minV)
                    if abs(mVal - minV) <= span * 1.8 && abs(mVal - maxV) <= span * 1.8 {
                        values.append(mVal)
                    }
                } else {
                    values.append(mVal)
                }
            }
            let goalVal = unit.chartValue(fromKg: profile.goalWeightKg)
            if let minV = values.min(), let maxV = values.max() {
                let span = max(2.0, maxV - minV)
                if abs(goalVal - minV) <= span * 1.6 {
                    values.append(goalVal)
                }
            } else {
                values.append(goalVal)
            }
        }

        guard let minVal = values.min(), let maxVal = values.max() else {
            return 60...100
        }
        let padding = max(0.8, (maxVal - minVal) * 0.14)
        return (minVal - padding)...(maxVal + padding)
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ZStack {
                AmoledPalette.background.ignoresSafeArea()

                ScrollViewReader { scrollProxy in
                    ScrollView {
                        VStack(spacing: 14) {
                            Color.clear
                                .frame(height: 0)
                                .id("chartsTopAnchor")

                            ChartTimeframeBar(timeframe: $timeframe, accent: accent) { tf in
                                rawSelectedDate = nil
                                if tf == .monthly, activeMonthMetrics == nil, let latest = allMonthlyMetrics.last {
                                    selectedMonthStart = latest.monthStart
                                }
                            }

                        if timeframe == .monthly, !allMonthlyMetrics.isEmpty {
                            MonthNavigatorBar(
                                allMonthlyMetrics: allMonthlyMetrics,
                                activeMonthIndex: activeMonthIndex,
                                activeMonthMetrics: activeMonthMetrics,
                                unit: unit,
                                accent: accent
                            ) { chosenMonthStart in
                                selectedMonthStart = chosenMonthStart
                                rawSelectedDate = nil
                            }
                        }

                        if filteredPoints.isEmpty {
                            EmptyChartCard(accent: accent)
                        } else {
                            if timeframe == .monthly, let currentMonth = activeMonthMetrics {
                                MonthlyHeroHeaderCard(
                                    month: currentMonth,
                                    priorMonth: priorMonthMetrics,
                                    isLosingGoal: summary.isLosingGoal,
                                    unit: unit,
                                    accent: accent
                                )
                            }

                            ChartInspectorBanner(
                                selectedPoint: selectedPoint,
                                filteredPoints: filteredPoints,
                                contextLabel: timeframe == .monthly ? (activeMonthMetrics?.shortLabel.uppercased() ?? "MONTH") : timeframe.rawValue.uppercased(),
                                unit: unit,
                                isLosingGoal: summary.isLosingGoal,
                                accent: accent
                            )

                            WeightTrendChartCard(
                                filteredPoints: filteredPoints,
                                varianceSegments: varianceSegments,
                                selectedPoint: selectedPoint,
                                rawSelectedDate: $rawSelectedDate,
                                yDomain: yDomain,
                                showReferenceLines: showReferenceLines,
                                nextMilestone: summary.nextMilestone,
                                goalWeightKg: profile.goalWeightKg,
                                isLosingGoal: summary.isLosingGoal,
                                unit: unit,
                                accent: accent
                            )

                            ChartLayerTogglesBar(
                                showVarianceBand: $showVarianceBand,
                                showReferenceLines: $showReferenceLines,
                                accent: accent
                            )

                            if timeframe == .monthly, let currentMonth = activeMonthMetrics {
                                MonthlyPerformanceCard(
                                    month: currentMonth,
                                    priorMonth: priorMonthMetrics,
                                    isLosingGoal: summary.isLosingGoal,
                                    unit: unit,
                                    accent: accent
                                )
                                MonthlyComparisonBarChartCard(
                                    bars: comparisonBarMonths,
                                    selectedMonthId: activeMonthMetrics?.id,
                                    selectedBarKey: $selectedBarKey,
                                    isLosingGoal: summary.isLosingGoal,
                                    unit: unit,
                                    accent: accent
                                )
                            } else {
                                PeriodStatsCard(
                                    timeframe: timeframe,
                                    filteredPoints: filteredPoints,
                                    isLosingGoal: summary.isLosingGoal,
                                    unit: unit,
                                    accent: accent
                                )
                            }
                        }

                        // Month-by-Month Progress Breakdown
                        MonthlyProgressListCard(
                            months: allMonthlyMetrics,
                            activeMonthId: activeMonthMetrics?.id,
                            isMonthlyMode: timeframe == .monthly,
                            isLosingGoal: summary.isLosingGoal,
                            unit: unit,
                            accent: accent
                        ) { chosenMonth in
                            withAnimation(.easeInOut(duration: 0.2)) {
                                timeframe = .monthly
                                selectedMonthStart = chosenMonth.monthStart
                                rawSelectedDate = nil
                                scrollProxy.scrollTo("chartsTopAnchor", anchor: .top)
                            }
                        }

                        // Deeper Analytics: Personal Records & BMI Spectrum
                        PersonalRecordsCard(
                            summary: summary,
                            unit: unit,
                            accent: accent
                        )

                        BMICard(
                            profile: profile,
                            summary: summary,
                            unit: unit,
                            accent: accent
                        )
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 90)
                    }
                }
            }
            .navigationTitle("Charts")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onLogWeightTap) {
                        Image(systemName: "plus")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.black)
                            .frame(width: 30, height: 30)
                            .background(accent, in: Circle())
                    }
                }
            }
            .onAppear {
                if !didInitSelectedMonth, let latestMonth = allMonthlyMetrics.last {
                    didInitSelectedMonth = true
                    selectedMonthStart = latestMonth.monthStart
                }
            }
            .onChange(of: profile.id) { _, _ in
                if let latestMonth = allMonthlyMetrics.last {
                    selectedMonthStart = latestMonth.monthStart
                }
                rawSelectedDate = nil
            }
            .onChange(of: selectedBarKey) { _, newKey in
                guard let key = newKey,
                      let target = comparisonBarMonths.first(where: { $0.barAxisLabel == key }) else {
                    return
                }
                withAnimation(.easeInOut(duration: 0.2)) {
                    selectedMonthStart = target.monthStart
                    rawSelectedDate = nil
                }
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
    return ChartsView(profile: profile, summary: summary, onLogWeightTap: {})
        .modelContainer(container)
        .preferredColorScheme(.dark)
}
#endif
