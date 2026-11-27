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

    private var unit: WeightUnit { profile.weightUnit }
    private var accent: Color { profile.accentTheme.primaryColor }

    private var filteredPoints: [TrendPoint] {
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
                values.append(unit.chartValue(fromKg: nextM.targetWeightKg))
            }
            // Include final goal in domain when within reasonable visual span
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

    var body: some View {
        NavigationStack {
            ZStack {
                AmoledPalette.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        timeframeBar

                        if filteredPoints.isEmpty {
                            emptyChartCard
                        } else {
                            inspectorBanner
                            mainChartCard
                            legendAndTogglesCard
                            periodStatsCard
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
                }
            }
            .navigationTitle("Charts")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onLogWeightTap) {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(accent)
                    }
                }
            }
        }
    }

    // MARK: - Timeframe Pills

    private var timeframeBar: some View {
        HStack(spacing: 6) {
            ForEach(ChartTimeframe.allCases) { tf in
                let isSelected = timeframe == tf
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        timeframe = tf
                        rawSelectedDate = nil
                    }
                } label: {
                    Text(tf.rawValue)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(isSelected ? .black : AmoledPalette.secondaryText)
                        .frame(maxWidth: .infinity)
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
            }
        }
    }

    // MARK: - Scrub Inspector Banner

    private var inspectorBanner: some View {
        let pt = selectedPoint ?? filteredPoints.last
        let isScrubbing = selectedPoint != nil

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(isScrubbing ? "INSPECTING POINT" : "LATEST IN \(timeframe.rawValue)")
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
            .frame(height: 300)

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

    // MARK: - Period Statistics Summary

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
    let profile = UserProfile(name: "Alex", goalWeightKg: 78.0)
    container.mainContext.insert(profile)
    SampleDataSeeder.seedSampleEntries(for: profile, context: container.mainContext)
    let summary = TrendEngine.analyze(profile: profile)
    return ChartsView(profile: profile, summary: summary, onLogWeightTap: {})
        .modelContainer(container)
        .preferredColorScheme(.dark)
}
#endif
