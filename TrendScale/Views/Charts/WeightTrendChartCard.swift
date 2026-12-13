import SwiftUI
import Charts

struct ChartInspectorBanner: View {
    let selectedPoint: TrendPoint?
    let filteredPoints: [TrendPoint]
    let contextLabel: String
    let unit: WeightUnit
    let isLosingGoal: Bool
    let accent: Color

    var body: some View {
        let isScrubbing = selectedPoint != nil

        VStack(alignment: .leading, spacing: 8) {
            if let pt = selectedPoint {
                // Active scrub inspection
                HStack {
                    Text("INSPECTING POINT")
                        .font(.caption2.weight(.bold))
                        .tracking(1.0)
                        .foregroundStyle(accent)

                    Spacer()

                    Text(pt.date.formatted(.dateTime.month(.abbreviated).day().year()))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AmoledPalette.primaryText)
                }

                HStack(spacing: 12) {
                    inspectorMetric(
                        label: "Scale",
                        value: unit.format(pt.rawWeightKg, includeUnit: true, decimals: 1),
                        color: AmoledPalette.primaryText
                    )

                    inspectorMetric(
                        label: "Trend",
                        value: unit.format(pt.trendWeightKg, includeUnit: true, decimals: 1),
                        color: accent
                    )

                    let delta = pt.deltaKg
                    let favorable = isLosingGoal ? delta <= 0 : delta >= 0
                    inspectorMetric(
                        label: "Delta",
                        value: unit.formatDelta(delta, includeUnit: true, decimals: 2),
                        color: favorable ? AmoledPalette.positiveGreen : AmoledPalette.warningAmber
                    )
                }
            } else if let first = filteredPoints.first, let last = filteredPoints.last {
                // Dynamic timeframe-scoped summary
                let spanDays = max(1.0, last.date.timeIntervalSince(first.date) / 86400.0)
                let periodTrendDelta = last.trendWeightKg - first.trendWeightKg
                let weeklyRate = spanDays >= 2.0 ? (periodTrendDelta / spanDays) * 7.0 : nil
                let isFavorable = isLosingGoal ? periodTrendDelta <= 0 : periodTrendDelta >= 0
                let deltaColor = abs(periodTrendDelta) < 0.04
                    ? AmoledPalette.primaryText
                    : (isFavorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed)

                HStack {
                    Text("\(contextLabel) SUMMARY")
                        .font(.caption2.weight(.bold))
                        .tracking(1.0)
                        .foregroundStyle(AmoledPalette.mutedText)

                    Spacer()

                    Text(dateSpanText(from: first.date, to: last.date))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AmoledPalette.primaryText)
                }

                HStack(spacing: 8) {
                    inspectorMetric(
                        label: "Period Change",
                        value: unit.formatDelta(periodTrendDelta, includeUnit: true, decimals: 1),
                        color: deltaColor,
                        alignment: .leading
                    )

                    Spacer(minLength: 4)

                    inspectorMetric(
                        label: "Start → End",
                        value: "\(unit.format(first.trendWeightKg, includeUnit: false, decimals: 1)) → \(unit.format(last.trendWeightKg, includeUnit: true, decimals: 1))",
                        color: AmoledPalette.primaryText,
                        alignment: .center
                    )
                    .layoutPriority(1)

                    Spacer(minLength: 4)

                    inspectorMetric(
                        label: "Avg / Week",
                        value: weeklyRate.map { unit.formatRatePerWeek($0) } ?? "—",
                        color: weeklyRate == nil ? AmoledPalette.mutedText : deltaColor,
                        alignment: .trailing
                    )
                }
            }
        }
        .amoledCard(padding: 14, cornerRadius: 18)
        .animation(.easeInOut(duration: 0.15), value: isScrubbing)
    }

    private func dateSpanText(from start: Date, to end: Date) -> String {
        let cal = Calendar.current
        if cal.component(.year, from: start) == cal.component(.year, from: end) {
            let s = start.formatted(.dateTime.month(.abbreviated).day())
            let e = end.formatted(.dateTime.month(.abbreviated).day().year())
            return "\(s) – \(e)"
        } else {
            let s = start.formatted(.dateTime.month(.abbreviated).day().year())
            let e = end.formatted(.dateTime.month(.abbreviated).day().year())
            return "\(s) – \(e)"
        }
    }

    private func inspectorMetric(
        label: String,
        value: String,
        color: Color,
        alignment: HorizontalAlignment = .leading
    ) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(AmoledPalette.mutedText)
                .lineLimit(1)
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.68)
        }
        .frame(maxWidth: alignment == .center ? nil : .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
    }
}

struct WeightTrendChartCard: View {
    let filteredPoints: [TrendPoint]
    let varianceSegments: [VarianceSegmentPoint]
    let selectedPoint: TrendPoint?
    @Binding var rawSelectedDate: Date?
    let yDomain: ClosedRange<Double>
    let showReferenceLines: Bool
    let nextMilestone: WeightMilestone?
    let goalWeightKg: Double
    let isLosingGoal: Bool
    let unit: WeightUnit
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Chart {
                // 1. Shaded green/red variance region vs 30 days prior (normalized yStart <= yEnd)
                ForEach(varianceSegments) { seg in
                    let lowVal = unit.chartValue(fromKg: min(seg.baselineKg, seg.trendKg))
                    let highVal = unit.chartValue(fromKg: max(seg.baselineKg, seg.trendKg))
                    AreaMark(
                        x: .value("Date", seg.date),
                        yStart: .value("VarianceLow", lowVal),
                        yEnd: .value("VarianceHigh", highVal),
                        series: .value("VarianceSeries", "seg-\(seg.seriesId)")
                    )
                    .foregroundStyle(
                        (seg.isFavorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed)
                            .opacity(0.18)
                    )
                }

                // 2. Dashed Horizontal Reference Lines (Next Milestone & Final Goal)
                if showReferenceLines {
                    if let nextM = nextMilestone {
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

                    let goalVal = unit.chartValue(fromKg: goalWeightKg)
                    if goalVal >= yDomain.lowerBound && goalVal <= yDomain.upperBound {
                        RuleMark(y: .value("Final Goal", goalVal))
                            .foregroundStyle(AmoledPalette.positiveGreen.opacity(0.85))
                            .lineStyle(StrokeStyle(lineWidth: 1.4, dash: [6, 4]))
                            .annotation(position: .bottom, alignment: .trailing) {
                                Text("Goal: \(unit.format(goalWeightKg))")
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
                    .foregroundStyle(AmoledPalette.primaryText.opacity(0.22))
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
                    let isFavorable = isLosingGoal
                        ? pt.rawWeightKg <= pt.trendWeightKg
                        : pt.rawWeightKg >= pt.trendWeightKg
                    PointMark(
                        x: .value("Date", pt.date),
                        y: .value("Scale", unit.chartValue(fromKg: pt.rawWeightKg))
                    )
                    .symbolSize(filteredPoints.count > 60 ? 18 : 30)
                    .foregroundStyle(isFavorable ? AmoledPalette.positiveGreen : AmoledPalette.primaryText.opacity(0.82))
                }

                // 6. Active Scrub Highlight Rule & Marker
                if let sel = selectedPoint {
                    RuleMark(x: .value("Selected", sel.date))
                        .foregroundStyle(AmoledPalette.primaryText.opacity(0.45))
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
                    .foregroundStyle(AmoledPalette.primaryText)
                }
            }
            .chartYScale(domain: yDomain)
            .chartXSelection(value: $rawSelectedDate)
            .chartYAxis {
                AxisMarks(position: .trailing) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6))
                        .foregroundStyle(AmoledPalette.hairline)
                    AxisValueLabel()
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(AmoledPalette.secondaryText)
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(AmoledPalette.hairline)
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
}

struct ChartLayerTogglesBar: View {
    @Binding var showVarianceBand: Bool
    @Binding var showReferenceLines: Bool
    let accent: Color

    var body: some View {
        HStack(spacing: 10) {
            Toggle(isOn: $showVarianceBand) {
                Label("30d Variance", systemImage: "waveform.path.ecg")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AmoledPalette.primaryText)
            }
            .tint(accent)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(AmoledPalette.cardSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(AmoledPalette.hairline, lineWidth: 1))

            Toggle(isOn: $showReferenceLines) {
                Label("Goal Lines", systemImage: "line.3.horizontal.decrease")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AmoledPalette.primaryText)
            }
            .tint(accent)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(AmoledPalette.cardSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(AmoledPalette.hairline, lineWidth: 1))
        }
    }
}
