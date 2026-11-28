import SwiftUI
import SwiftData
import Charts

struct ChartsView: View {
    let profile: UserProfile
    let summary: TrendSummary
    let onLogWeightTap: () -> Void

    @State private var timeframe: ChartTimeframe = .d90
    @State private var rawSelectedDate: Date? = nil
    @State private var showVarianceBand: Bool = true
    @State private var showReferenceLines: Bool = true

    // Monthly Analytics State
    @State private var selectedMonthStart: Date = Self.monthStart(for: Date())
    @State private var didInitSelectedMonth: Bool = false
    @State private var selectedBarKey: String? = nil

    private var unit: WeightUnit { profile.weightUnit }
    private var accent: Color { profile.accentTheme.primaryColor }

    // MARK: - Monthly Metrics Model

    private struct MonthlyMetrics: Identifiable {
        let id: String              // "yyyy-MM"
        let monthStart: Date
        let fullTitle: String       // "November 2026"
        let shortLabel: String      // "Nov"
        let barAxisLabel: String    // "Nov '26" or "Nov"
        let points: [TrendPoint]
        let startTrendKg: Double
        let endTrendKg: Double
        let netChangeKg: Double
        let bodyWeightPctChange: Double
        let monthLowKg: Double
        let monthHighKg: Double
        let weeklyRateKg: Double
        let daysWeighed: Int
        let totalDaysInMonth: Int
        let avgFluctuationKg: Double
    }

    private static func monthStart(for date: Date) -> Date {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: date)
        return cal.date(from: comps) ?? date
    }

    private static func monthKey(for date: Date) -> String {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", comps.year ?? 0, comps.month ?? 0)
    }

    /// Computes metrics for every calendar month present in `summary.allPoints` (sorted oldest -> newest).
    private var allMonthlyMetrics: [MonthlyMetrics] {
        let pts = summary.allPoints
        guard !pts.isEmpty else { return [] }

        let cal = Calendar.current
        let fullFmt = DateFormatter()
        fullFmt.dateFormat = "MMMM yyyy"
        let shortFmt = DateFormatter()
        shortFmt.dateFormat = "MMM"
        let shortYearFmt = DateFormatter()
        shortYearFmt.dateFormat = "MMM ''yy"

        var grouped: [String: (start: Date, items: [TrendPoint])] = [:]
        for pt in pts {
            let key = Self.monthKey(for: pt.date)
            if var bucket = grouped[key] {
                bucket.items.append(pt)
                grouped[key] = bucket
            } else {
                grouped[key] = (Self.monthStart(for: pt.date), [pt])
            }
        }

        let orderedBuckets = grouped.sorted { $0.value.start < $1.value.start }
        let distinctYears = Set(orderedBuckets.map { cal.component(.year, from: $0.value.start) })
        let includeYearOnBar = distinctYears.count > 1

        var results: [MonthlyMetrics] = []
        results.reserveCapacity(orderedBuckets.count)

        for (key, bucket) in orderedBuckets {
            let monthPts = bucket.items.sorted { $0.date < $1.date }
            guard let firstPt = monthPts.first, let lastPt = monthPts.last else { continue }

            // Use the closing trend point right before this month as the opening baseline when available
            let priorOpening = pts.last(where: { $0.date < bucket.start })
            let startTrendKg = priorOpening?.trendWeightKg ?? firstPt.trendWeightKg
            let baselineDate = priorOpening?.date ?? firstPt.date

            let endTrendKg = lastPt.trendWeightKg
            let netChangeKg = endTrendKg - startTrendKg
            let pctChange = startTrendKg > 0 ? (netChangeKg / startTrendKg) * 100.0 : 0.0

            let rawWeights = monthPts.map(\.rawWeightKg)
            let lowKg = rawWeights.min() ?? firstPt.rawWeightKg
            let highKg = rawWeights.max() ?? firstPt.rawWeightKg

            let elapsedDays = max(1.0, lastPt.date.timeIntervalSince(baselineDate) / 86400.0)
            let weeklyRateKg = (netChangeKg / elapsedDays) * 7.0

            let uniqueDays = Set(monthPts.map { cal.startOfDay(for: $0.date) }).count
            let totalDays = cal.range(of: .day, in: .month, for: bucket.start)?.count ?? 30
            let avgFluct = monthPts.map { abs($0.deltaKg) }.reduce(0, +) / Double(max(1, monthPts.count))

            results.append(MonthlyMetrics(
                id: key,
                monthStart: bucket.start,
                fullTitle: fullFmt.string(from: bucket.start),
                shortLabel: shortFmt.string(from: bucket.start),
                barAxisLabel: includeYearOnBar ? shortYearFmt.string(from: bucket.start) : shortFmt.string(from: bucket.start),
                points: monthPts,
                startTrendKg: startTrendKg,
                endTrendKg: endTrendKg,
                netChangeKg: netChangeKg,
                bodyWeightPctChange: pctChange,
                monthLowKg: lowKg,
                monthHighKg: highKg,
                weeklyRateKg: weeklyRateKg,
                daysWeighed: uniqueDays,
                totalDaysInMonth: totalDays,
                avgFluctuationKg: avgFluct
            ))
        }

        return results
    }

    private var activeMonthIndex: Int? {
        guard !allMonthlyMetrics.isEmpty else { return nil }
        let targetKey = Self.monthKey(for: selectedMonthStart)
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
        for pt in filteredPoints {
            values.append(unit.chartValue(fromKg: pt.rawWeightKg))
            values.append(unit.chartValue(fromKg: pt.trendWeightKg))
            if showVarianceBand, let prior = pt.prior30dTrendKg {
                values.append(unit.chartValue(fromKg: prior))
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

                ScrollView {
                    VStack(spacing: 14) {
                        timeframeBar

                        if timeframe == .monthly, !allMonthlyMetrics.isEmpty {
                            monthNavigatorBar
                        }

                        if filteredPoints.isEmpty {
                            emptyChartCard
                        } else {
                            if timeframe == .monthly, let currentMonth = activeMonthMetrics {
                                monthlyHeroHeader(currentMonth)
                            }

                            inspectorBanner
                            mainChartCard
                            legendAndTogglesCard

                            if timeframe == .monthly, let currentMonth = activeMonthMetrics {
                                monthlyPerformanceCard(currentMonth)
                                monthlyComparisonBarChartCard
                            } else {
                                periodStatsCard
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 90)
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

    // MARK: - Timeframe Pills (14D, 30D, 90D, 6M, 1Y, All, Monthly)

    private var timeframeBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(ChartTimeframe.allCases) { tf in
                    let isSelected = timeframe == tf
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            timeframe = tf
                            rawSelectedDate = nil
                            if tf == .monthly, activeMonthMetrics == nil, let latest = allMonthlyMetrics.last {
                                selectedMonthStart = latest.monthStart
                            }
                        }
                    } label: {
                        Text(tf.rawValue)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(isSelected ? .black : AmoledPalette.secondaryText)
                            .padding(.horizontal, tf == .monthly ? 13 : 11)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(isSelected ? accent : AmoledPalette.cardSurface)
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(isSelected ? Color.clear : AmoledPalette.hairline, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 1)
        }
    }

    // MARK: - Interactive Month Navigator (< November 2026 ▾ >)

    private var monthNavigatorBar: some View {
        let idx = activeMonthIndex ?? 0
        let canGoPrev = idx > 0
        let canGoNext = idx < allMonthlyMetrics.count - 1
        let currentTitle = activeMonthMetrics?.fullTitle ?? "Month"

        return HStack(spacing: 10) {
            Button {
                guard canGoPrev else { return }
                withAnimation(.easeInOut(duration: 0.2)) {
                    selectedMonthStart = allMonthlyMetrics[idx - 1].monthStart
                    rawSelectedDate = nil
                }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(canGoPrev ? .white : AmoledPalette.mutedText.opacity(0.4))
                    .frame(width: 36, height: 36)
                    .background(AmoledPalette.elevatedSurface, in: Circle())
            }
            .disabled(!canGoPrev)
            .buttonStyle(.plain)

            Spacer()

            Menu {
                ForEach(allMonthlyMetrics.reversed()) { m in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            selectedMonthStart = m.monthStart
                            rawSelectedDate = nil
                        }
                    } label: {
                        Text(m.fullTitle)
                        Text("\(m.daysWeighed) days • \(unit.formatDelta(m.netChangeKg, includeUnit: true, decimals: 1))")
                        if m.id == activeMonthMetrics?.id {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(currentTitle)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(accent)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(AmoledPalette.elevatedSurface)
                        .overlay(Capsule().strokeBorder(accent.opacity(0.35), lineWidth: 1))
                )
            }

            Spacer()

            Button {
                guard canGoNext else { return }
                withAnimation(.easeInOut(duration: 0.2)) {
                    selectedMonthStart = allMonthlyMetrics[idx + 1].monthStart
                    rawSelectedDate = nil
                }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(canGoNext ? .white : AmoledPalette.mutedText.opacity(0.4))
                    .frame(width: 36, height: 36)
                    .background(AmoledPalette.elevatedSurface, in: Circle())
            }
            .disabled(!canGoNext)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AmoledPalette.cardSurface)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(AmoledPalette.hairline, lineWidth: 1))
        )
    }

    // MARK: - Monthly Hero Header

    private func monthlyHeroHeader(_ m: MonthlyMetrics) -> some View {
        let comparison = monthComparisonPillInfo(current: m, prior: priorMonthMetrics)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(m.fullTitle.uppercased()) TREND")
                        .font(.caption2.weight(.bold))
                        .tracking(1.0)
                        .foregroundStyle(AmoledPalette.secondaryText)

                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(unit.format(m.endTrendKg, includeUnit: false, decimals: 1))
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                        if unit != .st {
                            Text(unit.symbol)
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(accent)
                        }
                    }
                }

                Spacer()

                if let pill = comparison {
                    Text(pill.text)
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(pill.isFavorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            (pill.isFavorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed).opacity(0.16),
                            in: Capsule()
                        )
                        .multilineTextAlignment(.trailing)
                }
            }

            HStack(spacing: 10) {
                compactMonthPill(label: "Month Low", value: unit.format(m.monthLowKg), color: accent)
                compactMonthPill(label: "Month High", value: unit.format(m.monthHighKg), color: .white)
                let netFav = summary.isLosingGoal ? m.netChangeKg <= 0 : m.netChangeKg >= 0
                compactMonthPill(
                    label: "Net Shift",
                    value: unit.formatDelta(m.netChangeKg, includeUnit: true, decimals: 1),
                    color: netFav ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed
                )
            }
        }
        .amoledCard(padding: 15, cornerRadius: 20)
    }

    private func compactMonthPill(label: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(AmoledPalette.mutedText)
            Text(value)
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private func monthComparisonPillInfo(current: MonthlyMetrics, prior: MonthlyMetrics?) -> (text: String, isFavorable: Bool)? {
        guard let prior else { return nil }
        if summary.isLosingGoal {
            let curLoss = -current.netChangeKg
            let prevLoss = -prior.netChangeKg
            let diff = curLoss - prevLoss
            if abs(diff) < 0.05 {
                return ("vs \(prior.shortLabel): Same pace", true)
            } else if diff > 0 {
                return ("vs \(prior.shortLabel): -\(unit.format(diff, includeUnit: true, decimals: 1)) more lost", true)
            } else {
                return ("vs \(prior.shortLabel): \(unit.format(abs(diff), includeUnit: true, decimals: 1)) less lost", false)
            }
        } else {
            let diff = current.netChangeKg - prior.netChangeKg
            if abs(diff) < 0.05 {
                return ("vs \(prior.shortLabel): Same pace", true)
            } else if diff > 0 {
                return ("vs \(prior.shortLabel): +\(unit.format(diff, includeUnit: true, decimals: 1)) more gained", true)
            } else {
                return ("vs \(prior.shortLabel): \(unit.format(abs(diff), includeUnit: true, decimals: 1)) less gained", false)
            }
        }
    }

    // MARK: - Scrub Inspector Banner

    private var inspectorBanner: some View {
        let pt = selectedPoint ?? filteredPoints.last
        let isScrubbing = selectedPoint != nil
        let contextLabel = timeframe == .monthly ? (activeMonthMetrics?.shortLabel.uppercased() ?? "MONTH") : timeframe.rawValue

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(isScrubbing ? "INSPECTING POINT" : "LATEST IN \(contextLabel)")
                    .font(.caption2.weight(.bold))
                    .tracking(1.0)
                    .foregroundStyle(isScrubbing ? accent : AmoledPalette.mutedText)

                Spacer()

                if let date = pt?.date {
                    Text(date.formatted(.dateTime.month(.abbreviated).day().year()))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                }
            }

            if let pt = pt {
                HStack(spacing: 12) {
                    inspectorMetric(
                        label: "Scale",
                        value: unit.format(pt.rawWeightKg, includeUnit: true, decimals: 1),
                        color: .white
                    )

                    inspectorMetric(
                        label: "Trend",
                        value: unit.format(pt.trendWeightKg, includeUnit: true, decimals: 1),
                        color: accent
                    )

                    let delta = pt.deltaKg
                    let favorable = summary.isLosingGoal ? delta <= 0 : delta >= 0
                    inspectorMetric(
                        label: "Delta",
                        value: unit.formatDelta(delta, includeUnit: true, decimals: 2),
                        color: favorable ? AmoledPalette.positiveGreen : AmoledPalette.warningAmber
                    )
                }
            }
        }
        .amoledCard(padding: 14, cornerRadius: 18)
    }

    private func inspectorMetric(label: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(AmoledPalette.mutedText)
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Main Interactive Swift Chart

    private var mainChartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Chart {
                // 1. Shaded green/red variance region vs 30 days prior
                ForEach(varianceSegments) { seg in
                    AreaMark(
                        x: .value("Date", seg.date),
                        yStart: .value("30d Prior", unit.chartValue(fromKg: seg.baselineKg)),
                        yEnd: .value("Trend", unit.chartValue(fromKg: seg.trendKg)),
                        series: .value("VarianceSeries", "seg-\(seg.seriesId)")
                    )
                    .foregroundStyle(
                        (seg.isFavorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed)
                            .opacity(0.18)
                    )
                }

                // 2. Dashed Horizontal Reference Lines (Next Milestone & Final Goal)
                if showReferenceLines {
                    if let nextM = summary.nextMilestone {
                        let mVal = unit.chartValue(fromKg: nextM.targetWeightKg)
                        if mVal >= yDomain.lowerBound && mVal <= yDomain.upperBound {
                            RuleMark(y: .value("Next Milestone", mVal))
                                .foregroundStyle(AmoledPalette.warningAmber.opacity(0.8))
                                .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                                .annotation(position: .top, alignment: .trailing) {
                                    Text("M\(nextM.index): \(unit.format(nextM.targetWeightKg))")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(AmoledPalette.warningAmber)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(AmoledPalette.background.opacity(0.85), in: Capsule())
                                }
                        }
                    }

                    let goalVal = unit.chartValue(fromKg: profile.goalWeightKg)
                    if goalVal >= yDomain.lowerBound && goalVal <= yDomain.upperBound {
                        RuleMark(y: .value("Final Goal", goalVal))
                            .foregroundStyle(AmoledPalette.positiveGreen.opacity(0.85))
                            .lineStyle(StrokeStyle(lineWidth: 1.4, dash: [6, 4]))
                            .annotation(position: .bottom, alignment: .trailing) {
                                Text("Goal: \(unit.format(profile.goalWeightKg))")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(AmoledPalette.positiveGreen)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(AmoledPalette.background.opacity(0.85), in: Capsule())
                            }
                    }
                }

                // 3. Thin Stems connecting each weigh-in dot to the smooth trend curve
                ForEach(filteredPoints) { pt in
                    RuleMark(
                        x: .value("Date", pt.date),
                        yStart: .value("Trend", unit.chartValue(fromKg: pt.trendWeightKg)),
                        yEnd: .value("Scale", unit.chartValue(fromKg: pt.rawWeightKg))
                    )
                    .foregroundStyle(Color.white.opacity(0.22))
                    .lineStyle(StrokeStyle(lineWidth: 1.0))
                }

                // 4. Smooth Trend Curve
                ForEach(filteredPoints) { pt in
                    LineMark(
                        x: .value("Date", pt.date),
                        y: .value("Trend", unit.chartValue(fromKg: pt.trendWeightKg))
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.8, lineCap: .round))
                }

                // 5. Individual Daily Weigh-In Dots
                ForEach(filteredPoints) { pt in
                    let isFavorable = summary.isLosingGoal
                        ? pt.rawWeightKg <= pt.trendWeightKg
                        : pt.rawWeightKg >= pt.trendWeightKg
                    PointMark(
                        x: .value("Date", pt.date),
                        y: .value("Scale", unit.chartValue(fromKg: pt.rawWeightKg))
                    )
                    .symbolSize(filteredPoints.count > 60 ? 18 : 30)
                    .foregroundStyle(isFavorable ? AmoledPalette.positiveGreen : Color.white.opacity(0.82))
                }

                // 6. Active Scrub Highlight Rule & Marker
                if let sel = selectedPoint {
                    RuleMark(x: .value("Selected", sel.date))
                        .foregroundStyle(Color.white.opacity(0.45))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))

                    PointMark(
                        x: .value("Selected", sel.date),
                        y: .value("Selected Trend", unit.chartValue(fromKg: sel.trendWeightKg))
                    )
                    .symbolSize(70)
                    .foregroundStyle(accent)

                    PointMark(
                        x: .value("Selected", sel.date),
                        y: .value("Selected Scale", unit.chartValue(fromKg: sel.rawWeightKg))
                    )
                    .symbolSize(60)
                    .foregroundStyle(.white)
                }
            }
            .chartYScale(domain: yDomain)
            .chartXSelection(value: $rawSelectedDate)
            .chartYAxis {
                AxisMarks(position: .trailing) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6))
                        .foregroundStyle(Color.white.opacity(0.08))
                    AxisValueLabel()
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(AmoledPalette.secondaryText)
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(Color.white.opacity(0.05))
                    AxisValueLabel()
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.secondaryText)
                }
            }
            .frame(height: 290)

            Text("Tap or drag across the chart to inspect exact daily scale, trend, and delta values.")
                .font(.caption2)
                .foregroundStyle(AmoledPalette.mutedText)
        }
        .amoledCard(padding: 14, cornerRadius: 20)
    }

    // MARK: - Legend & Layer Toggles

    private var legendAndTogglesCard: some View {
        HStack(spacing: 10) {
            Toggle(isOn: $showVarianceBand) {
                Label("30d Variance", systemImage: "waveform.path.ecg")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
            }
            .tint(accent)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(AmoledPalette.cardSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(AmoledPalette.hairline, lineWidth: 1))

            Toggle(isOn: $showReferenceLines) {
                Label("Goal Lines", systemImage: "line.3.horizontal.decrease")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
            }
            .tint(accent)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(AmoledPalette.cardSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(AmoledPalette.hairline, lineWidth: 1))
        }
    }

    // MARK: - Monthly Performance & Comparison Card + 2x2 Pure Weight Grid

    private func monthlyPerformanceCard(_ m: MonthlyMetrics) -> some View {
        let netFavorable = summary.isLosingGoal ? m.netChangeKg <= 0 : m.netChangeKg >= 0
        let rateFavorable = summary.isLosingGoal ? m.weeklyRateKg <= 0 : m.weeklyRateKg >= 0

        let momBannerText: String = {
            let netStr = unit.formatDelta(m.netChangeKg, includeUnit: true, decimals: 1)
            guard let prior = priorMonthMetrics else {
                return "First recorded month • Net change: \(netStr)"
            }
            if summary.isLosingGoal {
                let diff = (-m.netChangeKg) - (-prior.netChangeKg)
                if abs(diff) < 0.05 {
                    return "vs \(prior.fullTitle): \(netStr) (matching prior month pace)"
                } else if diff > 0 {
                    return "vs \(prior.fullTitle): \(netStr) (+\(unit.format(diff, includeUnit: true, decimals: 1)) more lost)"
                } else {
                    return "vs \(prior.fullTitle): \(netStr) (\(unit.format(abs(diff), includeUnit: true, decimals: 1)) less lost)"
                }
            } else {
                let diff = m.netChangeKg - prior.netChangeKg
                if abs(diff) < 0.05 {
                    return "vs \(prior.fullTitle): \(netStr) (matching prior month pace)"
                } else if diff > 0 {
                    return "vs \(prior.fullTitle): \(netStr) (+\(unit.format(diff, includeUnit: true, decimals: 1)) more gained)"
                } else {
                    return "vs \(prior.fullTitle): \(netStr) (\(unit.format(abs(diff), includeUnit: true, decimals: 1)) less gained)"
                }
            }
        }()

        let priorRateSub: String = {
            guard let prior = priorMonthMetrics else { return "First tracked month" }
            return "vs \(prior.shortLabel): \(unit.formatRatePerWeek(prior.weeklyRateKg))"
        }()

        let pctSign = m.bodyWeightPctChange > 0.01 ? "+" : ""
        let pctStr = String(format: "%@%.1f%% body wt", pctSign, m.bodyWeightPctChange)

        return VStack(alignment: .leading, spacing: 14) {
            SectionCardHeader(
                title: "Monthly Performance & Comparison",
                icon: "calendar.badge.clock",
                accent: accent,
                trailingBadge: m.shortLabel
            )

            // Month-over-Month Banner
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("\(unit.format(m.startTrendKg)) → \(unit.format(m.endTrendKg))")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                    Spacer()
                    Text(unit.formatDelta(m.netChangeKg, includeUnit: true, decimals: 1))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(netFavorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed)
                }

                Text(momBannerText)
                    .font(.caption)
                    .foregroundStyle(AmoledPalette.secondaryText)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [(netFavorable ? AmoledPalette.positiveGreen : accent).opacity(0.16), AmoledPalette.elevatedSurface],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder((netFavorable ? AmoledPalette.positiveGreen : accent).opacity(0.32), lineWidth: 1)
                    )
            )

            // 2x2 Pure Weight & Trend Stat Grid
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                monthlyGridTile(
                    title: summary.isLosingGoal ? "Total Loss" : "Total Change",
                    primaryValue: unit.formatDelta(m.netChangeKg, includeUnit: true, decimals: 1),
                    primaryColor: netFavorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed,
                    subtitle: pctStr
                )

                monthlyGridTile(
                    title: "Month Range",
                    primaryValue: "\(unit.format(m.monthLowKg, includeUnit: false)) – \(unit.format(m.monthHighKg, includeUnit: true))",
                    primaryColor: .white,
                    subtitle: "Low to High scale"
                )

                monthlyGridTile(
                    title: "Trend Rate",
                    primaryValue: unit.formatRatePerWeek(m.weeklyRateKg),
                    primaryColor: rateFavorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed,
                    subtitle: priorRateSub
                )

                monthlyGridTile(
                    title: "Tracking Consistency",
                    primaryValue: "\(m.daysWeighed) / \(m.totalDaysInMonth) days",
                    primaryColor: accent,
                    subtitle: "Avg fluct ±\(unit.format(m.avgFluctuationKg, includeUnit: true, decimals: 2))"
                )
            }
        }
        .amoledCard()
    }

    private func monthlyGridTile(title: String, primaryValue: String, primaryColor: Color, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AmoledPalette.secondaryText)

            Text(primaryValue)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(primaryColor)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(subtitle)
                .font(.caption2.monospacedDigit())
                .foregroundStyle(AmoledPalette.mutedText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    // MARK: - Monthly Weight Loss Comparison Bar Chart

    private var monthlyComparisonBarChartCard: some View {
        let bars = comparisonBarMonths
        let selectedId = activeMonthMetrics?.id

        return VStack(alignment: .leading, spacing: 12) {
            SectionCardHeader(
                title: summary.isLosingGoal ? "Monthly Weight Loss Comparison" : "Monthly Weight Change Comparison",
                icon: "chart.bar.fill",
                accent: accent,
                trailingBadge: "Tap a bar"
            )

            Chart(bars) { m in
                // Positive bar height represents favorable progress (weight lost for losing goals)
                let rawDisplayChange = summary.isLosingGoal ? -m.netChangeKg : m.netChangeKg
                let barVal = unit == .kg ? rawDisplayChange : rawDisplayChange * WeightUnit.lbsPerKg
                let isSelected = m.id == selectedId
                let isFavorable = rawDisplayChange >= 0

                BarMark(
                    x: .value("Month", m.barAxisLabel),
                    y: .value("Change", barVal)
                )
                .foregroundStyle(
                    isSelected
                        ? accent
                        : (isFavorable ? AmoledPalette.positiveGreen.opacity(0.45) : AmoledPalette.negativeRed.opacity(0.55))
                )
                .cornerRadius(7)
                .annotation(position: barVal >= 0 ? .top : .bottom, alignment: .center) {
                    Text(String(format: "%.1f", abs(barVal)))
                        .font(.system(size: 10, weight: isSelected ? .bold : .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? .white : AmoledPalette.secondaryText)
                }
            }
            .chartXSelection(value: $selectedBarKey)
            .chartYAxis {
                AxisMarks(position: .trailing) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6))
                        .foregroundStyle(Color.white.opacity(0.08))
                    AxisValueLabel()
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(AmoledPalette.secondaryText)
                }
            }
            .chartXAxis {
                AxisMarks { _ in
                    AxisValueLabel()
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AmoledPalette.secondaryText)
                }
            }
            .frame(height: 185)

            Text(summary.isLosingGoal
                 ? "Bars above zero show net weight lost (\(unit == .kg ? "kg" : "lbs")). Tap any month bar to inspect it."
                 : "Net monthly trend shift (\(unit == .kg ? "kg" : "lbs")). Tap any month bar to inspect it.")
                .font(.caption2)
                .foregroundStyle(AmoledPalette.mutedText)
        }
        .amoledCard()
    }

    // MARK: - Non-Monthly Period Statistics Summary

    private var periodStatsCard: some View {
        let rawWeights = filteredPoints.map(\.rawWeightKg)
        let periodLow = rawWeights.min() ?? 0
        let periodHigh = rawWeights.max() ?? 0
        let periodDelta = (filteredPoints.last?.trendWeightKg ?? 0) - (filteredPoints.first?.trendWeightKg ?? 0)
        let avgAbsDelta = filteredPoints.map { abs($0.deltaKg) }.reduce(0, +) / Double(max(1, filteredPoints.count))

        return VStack(alignment: .leading, spacing: 12) {
            SectionCardHeader(
                title: "\(timeframe.rawValue) Statistics",
                icon: "chart.bar.xaxis",
                accent: accent,
                trailingBadge: "\(filteredPoints.count) Logs"
            )

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                statTile("Period Change", unit.formatDelta(periodDelta, includeUnit: true, decimals: 1),
                         (summary.isLosingGoal ? periodDelta <= 0 : periodDelta >= 0) ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed)
                statTile("Period Low", unit.format(periodLow), accent)
                statTile("Period High", unit.format(periodHigh), .white)
                statTile("Avg Fluctuation", "±\(unit.format(avgAbsDelta, includeUnit: true, decimals: 2))", AmoledPalette.secondaryText)
            }
        }
        .amoledCard()
    }

    private func statTile(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(AmoledPalette.mutedText)
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var emptyChartCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "chart.xyaxis.line")
                .font(.system(size: 38))
                .foregroundStyle(accent)
            Text("No Chart Data Yet")
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)
            Text("Log at least 2 weigh-ins to plot your moving-average curve, daily stems, and 30-day variance shading.")
                .font(.caption)
                .foregroundStyle(AmoledPalette.secondaryText)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .amoledCard(padding: 28)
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
