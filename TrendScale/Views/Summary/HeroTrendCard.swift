import SwiftUI

struct HeroTrendCard: View {
    let summary: TrendSummary
    let unit: WeightUnit
    let smoothingMethod: SmoothingMethod
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header row
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("MOVING AVERAGE TREND")
                        .font(.caption2.weight(.bold))
                        .tracking(1.1)
                        .foregroundStyle(AmoledPalette.secondaryText)

                    Text(smoothingMethod.shortName)
                        .font(.caption2)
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

            // Hero large moving average weight
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let trendKg = summary.currentTrendWeightKg {
                    Text(unit.format(trendKg, includeUnit: false, decimals: 1))
                        .font(.system(size: 52, weight: .bold, design: .rounded))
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
                        .font(.system(size: 52, weight: .bold, design: .rounded))
                        .foregroundStyle(AmoledPalette.mutedText)
                }

                Spacer()

                if let rawKg = summary.latestRawWeightKg, let trendKg = summary.currentTrendWeightKg {
                    let delta = rawKg - trendKg
                    let isFavorable = summary.isLosingGoal ? delta <= 0 : delta >= 0
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("vs Scale")
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.mutedText)
                        Text(unit.formatDelta(delta, includeUnit: true, decimals: 1))
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(isFavorable ? AmoledPalette.positiveGreen : AmoledPalette.warningAmber)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }

            Divider()
                .overlay(AmoledPalette.hairline)

            // 3 Metric Pills: Raw Latest, 10-Day Best, Net Change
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
