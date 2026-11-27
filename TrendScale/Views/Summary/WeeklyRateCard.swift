import SwiftUI

struct WeeklyRateCard: View {
    let summary: TrendSummary
    let unit: WeightUnit
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionCardHeader(
                title: "Weekly Rate",
                icon: "gauge.with.dots.needle.67percent",
                accent: accent,
                trailingBadge: summary.isWeeklyRate7dTrueWoW ? "True WoW" : "Estimated"
            )

            HStack(spacing: 12) {
                rateTile(
                    title: "7-Day Rate",
                    subtitle: summary.isWeeklyRate7dTrueWoW ? "7d avg vs prior 7d" : "Recent trend pace",
                    rateKgPerWeek: summary.weeklyRate7dKg
                )

                rateTile(
                    title: "30-Day Rate",
                    subtitle: "Trailing 30d trend",
                    rateKgPerWeek: summary.weeklyRate30dKg
                )
            }
        }
        .amoledCard()
    }

    private func rateTile(title: String, subtitle: String, rateKgPerWeek: Double?) -> some View {
        let color: Color = {
            guard let rate = rateKgPerWeek else { return AmoledPalette.mutedText }
            if abs(rate) < 0.03 { return .white }
            let favorable = summary.isLosingGoal ? rate < 0 : rate > 0
            return favorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed
        }()

        let arrowIcon: String = {
            guard let rate = rateKgPerWeek else { return "minus" }
            if rate < -0.02 { return "arrow.down.right" }
            if rate > 0.02 { return "arrow.up.right" }
            return "arrow.right"
        }()

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AmoledPalette.secondaryText)
                Spacer()
                Image(systemName: arrowIcon)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(color)
            }

            Text(rateKgPerWeek.map { unit.formatRatePerWeek($0) } ?? "Need more data")
                .font(.headline.weight(.bold).monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(AmoledPalette.mutedText)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
