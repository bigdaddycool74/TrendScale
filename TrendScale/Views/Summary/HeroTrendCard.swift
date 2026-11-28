import SwiftUI
import Charts

struct HeroTrendCard: View {
    let summary: TrendSummary
    let unit: WeightUnit
    let smoothingMethod: SmoothingMethod
    let accent: Color

    /// Last 10 days of weigh-ins (or up to last 10 points if fewer days exist) for the compact sparkline.
    private var sparklinePoints: [TrendPoint] {
        let source = summary.activePoints.isEmpty ? summary.allPoints : summary.activePoints
        guard let latestDate = source.last?.date else { return [] }
        let tenDaysAgo = Calendar.current.date(byAdding: .day, value: -10, to: latestDate)
            ?? latestDate.addingTimeInterval(-10 * 86400)
        let recent = source.filter { $0.date >= tenDaysAgo }
        if recent.count >= 2 {
            return recent
        }
        return Array(source.suffix(10))
    }

    private var sparklineYDomain: ClosedRange<Double> {
        let vals = sparklinePoints.flatMap { [
            unit.chartValue(fromKg: $0.rawWeightKg),
            unit.chartValue(fromKg: $0.trendWeightKg)
        ] }
        guard let lo = vals.min(), let hi = vals.max() else { return 0...1 }
        let pad = max(0.25, (hi - lo) * 0.22)
        return (lo - pad)...(hi + pad)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            // Header row
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("MOVING AVERAGE TREND")
                        .font(.caption2.weight(.bold))
                        .tracking(1.1)
                        .foregroundStyle(AmoledPalette.secondaryText)

                    Text(smoothingMethod.shortName)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(accent)
                }

                Spacer()

                if let latestDate = summary.latestEntryDate {
                    Text(latestDate.formatted(.dateTime.month(.abbreviated).day()))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AmoledPalette.secondaryText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(AmoledPalette.elevatedSurface, in: Capsule())
                }
            }

            // Hero large moving average weight + borderless 10-day sparkline on the right
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if let trendKg = summary.currentTrendWeightKg {
                            Text(unit.format(trendKg, includeUnit: false, decimals: 1))
                                .font(.system(size: 48, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .minimumScaleFactor(0.7)
                                .lineLimit(1)

                            if unit != .st {
                                Text(unit.symbol)
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(accent)
                            }
                        } else {
                            Text("--.-")
                                .font(.system(size: 48, weight: .bold, design: .rounded))
                                .foregroundStyle(AmoledPalette.mutedText)
                        }
                    }

                    if let rawKg = summary.latestRawWeightKg, let trendKg = summary.currentTrendWeightKg {
                        let delta = rawKg - trendKg
                        let isFavorable = summary.isLosingGoal ? delta <= 0 : delta >= 0
                        HStack(spacing: 4) {
                            Text("vs Scale")
                                .font(.caption2)
                                .foregroundStyle(AmoledPalette.mutedText)
                            Text(unit.formatDelta(delta, includeUnit: true, decimals: 1))
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundStyle(isFavorable ? AmoledPalette.positiveGreen : AmoledPalette.warningAmber)
                        }
                    }
                }

                Spacer(minLength: 4)

                // Compact borderless 10-day sparkline
                if sparklinePoints.count >= 2 {
                    VStack(alignment: .trailing, spacing: 3) {
                        Chart(sparklinePoints) { pt in
                            AreaMark(
                                x: .value("Date", pt.date),
                                yStart: .value("Base", sparklineYDomain.lowerBound),
                                yEnd: .value("Trend", unit.chartValue(fromKg: pt.trendWeightKg))
                            )
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [accent.opacity(0.24), accent.opacity(0.0)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )

                            PointMark(
                                x: .value("Date", pt.date),
                                y: .value("Raw", unit.chartValue(fromKg: pt.rawWeightKg))
                            )
                            .symbolSize(16)
                            .foregroundStyle(Color.white.opacity(0.38))

                            LineMark(
                                x: .value("Date", pt.date),
                                y: .value("Trend", unit.chartValue(fromKg: pt.trendWeightKg))
                            )
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(accent)
                            .lineStyle(StrokeStyle(lineWidth: 2.3, lineCap: .round))
                        }
                        .chartYScale(domain: sparklineYDomain)
                        .chartXAxis(.hidden)
                        .chartYAxis(.hidden)
                        .chartLegend(.hidden)
                        .frame(width: 118, height: 56)

                        Text("10-DAY TREND")
                            .font(.system(size: 8, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(AmoledPalette.mutedText)
                    }
                }
            }

            Divider()
                .overlay(AmoledPalette.hairline)

            // 3 Metric Pills: Latest Scale, 10-Day Best, Net Change
            HStack(spacing: 10) {
                metricCell(
                    label: "Latest Scale",
                    value: summary.latestRawWeightKg.map { unit.format($0, includeUnit: true, decimals: 1) } ?? "—",
                    valueColor: .white
                )

                metricCell(
                    label: "10-Day Best",
                    value: summary.tenDayBestKg.map { unit.format($0, includeUnit: true, decimals: 1) } ?? "—",
                    valueColor: accent
                )

                metricCell(
                    label: "Net Change",
                    value: summary.netChangeKg.map { unit.formatDelta($0, includeUnit: true, decimals: 1) } ?? "—",
                    valueColor: netChangeColor
                )
            }
        }
        .amoledCard(padding: 18, cornerRadius: 22)
    }

    private var netChangeColor: Color {
        guard let net = summary.netChangeKg else { return AmoledPalette.secondaryText }
        if abs(net) < 0.05 { return .white }
        let favorable = summary.isLosingGoal ? net < 0 : net > 0
        return favorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed
    }

    private func metricCell(label: String, value: String, valueColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(AmoledPalette.secondaryText)
                .lineLimit(1)

            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
