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
            // Header row: "CURRENT WEIGHT" + latest entry date pill
            HStack {
                Text("CURRENT WEIGHT")
                    .font(.caption2.weight(.bold))
                    .tracking(1.1)
                    .foregroundStyle(AmoledPalette.secondaryText)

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

            // Primary Hero: Latest Scale Weight + "vs Trend" delta below + compact 10-day sparkline on right
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if let rawKg = summary.latestRawWeightKg {
                            Text(unit.format(rawKg, includeUnit: false, decimals: 1))
                                .font(.system(size: 48, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(AmoledPalette.primaryText)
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
                        let arrow = delta < -0.04 ? "↓" : (delta > 0.04 ? "↑" : "")
                        HStack(spacing: 4) {
                            Text("vs Trend")
                                .font(.caption2)
                                .foregroundStyle(AmoledPalette.mutedText)
                            Text("\(unit.formatDelta(delta, includeUnit: true, decimals: 1))\(arrow.isEmpty ? "" : " \(arrow)")")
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
                            .foregroundStyle(AmoledPalette.primaryText.opacity(0.38))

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

            // 3 Bottom Stat Boxes: Moving Avg Trend (value + algorithm pill), 10-Day Best, Net Change
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Moving Avg Trend")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(AmoledPalette.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    HStack(alignment: .center, spacing: 5) {
                        Text(summary.currentTrendWeightKg.map { unit.format($0, includeUnit: true, decimals: 1) } ?? "—")
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(accent)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        Text(smoothingMethod.shortName)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(AmoledPalette.secondaryText)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(AmoledPalette.subtleFill, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                .frame(minWidth: 126, maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
                .padding(.vertical, 8)
                .padding(.horizontal, 9)
                .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                metricCell(
                    label: "10-Day Best",
                    value: summary.tenDayBestKg.map { unit.format($0, includeUnit: true, decimals: 1) } ?? "—",
                    valueColor: AmoledPalette.primaryText
                )

                metricCell(
                    label: "Net Change",
                    value: effectiveNetChangeKg.map { unit.formatDelta($0, includeUnit: true, decimals: 1) } ?? "—",
                    valueColor: netChangeColor
                )
            }
        }
        .amoledCard(padding: 18, cornerRadius: 22)
    }

    private var effectiveNetChangeKg: Double? {
        summary.rawNetChangeKg ?? summary.netChangeKg
    }

    private var netChangeColor: Color {
        guard let net = effectiveNetChangeKg else { return AmoledPalette.secondaryText }
        if abs(net) < 0.05 { return AmoledPalette.primaryText }
        let favorable = summary.isLosingGoal ? net < 0 : net > 0
        return favorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed
    }

    private func metricCell(label: String, value: String, valueColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(AmoledPalette.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .padding(.horizontal, 9)
        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
