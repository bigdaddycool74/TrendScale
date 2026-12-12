import SwiftUI

struct PeriodStatsCard: View {
    let timeframe: ChartTimeframe
    let filteredPoints: [TrendPoint]
    let isLosingGoal: Bool
    let unit: WeightUnit
    let accent: Color

    var body: some View {
        let rawWeights = filteredPoints.map(\.rawWeightKg)
        let periodLow = rawWeights.min() ?? 0
        let periodHigh = rawWeights.max() ?? 0
        let periodDelta = (filteredPoints.last?.trendWeightKg ?? 0) - (filteredPoints.first?.trendWeightKg ?? 0)
        let avgAbsDelta = filteredPoints.map { abs($0.deltaKg) }.reduce(0, +) / Double(max(1, filteredPoints.count))

        VStack(alignment: .leading, spacing: 12) {
            SectionCardHeader(
                title: "\(timeframe.rawValue) Statistics",
                icon: "chart.bar.xaxis",
                accent: accent,
                trailingBadge: "\(filteredPoints.count) Logs"
            )

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                statTile("Period Change", unit.formatDelta(periodDelta, includeUnit: true, decimals: 1),
                         (isLosingGoal ? periodDelta <= 0 : periodDelta >= 0) ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed)
                statTile("Period Low", unit.format(periodLow), accent)
                statTile("Period High", unit.format(periodHigh), AmoledPalette.primaryText)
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
}

struct EmptyChartCard: View {
    let accent: Color

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "chart.xyaxis.line")
                .font(.system(size: 38))
                .foregroundStyle(accent)
            Text("No Chart Data Yet")
                .font(.headline.weight(.bold))
                .foregroundStyle(AmoledPalette.primaryText)
            Text("Log at least 2 weigh-ins to plot your moving-average curve, daily stems, and 30-day variance shading.")
                .font(.caption)
                .foregroundStyle(AmoledPalette.secondaryText)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .amoledCard(padding: 28)
    }
}
