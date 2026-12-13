import SwiftUI

/// Compact 4-tile Weight Trends strip (`7D`, `30D`, `90D`, `All Time`) for the Summary tab,
/// with a subtle header toggle between Total Change (`Total Lost`) and `Weekly Rate`.
struct WeeklyRateCard: View {
    let summary: TrendSummary
    let unit: WeightUnit
    let accent: Color

    enum TrendDisplayMode: String, CaseIterable, Identifiable {
        case totalLost
        case weeklyRate

        var id: String { rawValue }
    }

    @State private var displayMode: TrendDisplayMode = .totalLost

    private var allTimeTotalKg: Double? {
        summary.rawNetChangeKg ?? summary.netChangeKg
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Card Header + Subtle Total Lost / Weekly Rate Toggle
            HStack(spacing: 8) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 24, height: 24)
                    .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                Text("Weight Trends")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AmoledPalette.primaryText)

                Spacer(minLength: 4)

                HStack(spacing: 2) {
                    modeToggleButton(
                        title: summary.isLosingGoal ? "Total Lost" : "Total",
                        mode: .totalLost
                    )
                    modeToggleButton(
                        title: "Weekly Rate",
                        mode: .weeklyRate
                    )
                }
                .padding(2)
                .background(AmoledPalette.elevatedSurface, in: Capsule())
            }

            // Single-Row 4-Tile Strip: 7D, 30D, 90D, All Time
            HStack(spacing: 8) {
                trendTile(
                    label: "7D",
                    valueKg: displayMode == .totalLost ? summary.change7dKg : summary.weeklyRate7dKg
                )
                trendTile(
                    label: "30D",
                    valueKg: displayMode == .totalLost ? summary.change30dKg : summary.weeklyRate30dKg
                )
                trendTile(
                    label: "90D",
                    valueKg: displayMode == .totalLost ? summary.change90dKg : summary.weeklyRate90dKg
                )
                trendTile(
                    label: "All Time",
                    valueKg: displayMode == .totalLost ? allTimeTotalKg : summary.weeklyRateAllTimeKg
                )
            }
        }
        .amoledCard()
    }

    private func modeToggleButton(title: String, mode: TrendDisplayMode) -> some View {
        let isSelected = displayMode == mode
        return Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                displayMode = mode
            }
        } label: {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(isSelected ? .black : AmoledPalette.secondaryText)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    Capsule().fill(isSelected ? accent : Color.clear)
                )
                .lineLimit(1)
                .fixedSize()
        }
        .buttonStyle(.plain)
    }

    private func valueColor(for valueKg: Double?) -> Color {
        guard let val = valueKg else { return AmoledPalette.mutedText }
        if abs(val) < 0.03 { return AmoledPalette.primaryText }
        let favorable = summary.isLosingGoal ? val < 0 : val > 0
        return favorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed
    }

    private func formattedNumber(for valueKg: Double?) -> String {
        guard let val = valueKg else { return "—" }
        let converted = unit == .kg ? val : val * WeightUnit.lbsPerKg
        let sign = converted > 0.005 ? "+" : ""
        let decimals = displayMode == .weeklyRate ? 2 : 1
        return String(format: "%@%.\(decimals)f", sign, converted)
    }

    private var unitCaption: String {
        if displayMode == .weeklyRate {
            return unit == .kg ? "kg/wk" : "lb/wk"
        } else {
            return unit == .kg ? "kg" : "lbs"
        }
    }

    private func trendTile(label: String, valueKg: Double?) -> some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(AmoledPalette.mutedText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            Text(formattedNumber(for: valueKg))
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(valueColor(for: valueKg))
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(valueKg == nil ? "—" : unitCaption)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(AmoledPalette.mutedText)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 4)
        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
