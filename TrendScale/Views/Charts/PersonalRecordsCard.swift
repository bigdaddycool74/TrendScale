import SwiftUI

/// Deeper analytics card on the Charts tab surfacing Best 7-Day Drop,
/// Longest Downward Trend streak, and current 7d-vs-30d momentum badge.
struct PersonalRecordsCard: View {
    let summary: TrendSummary
    let unit: WeightUnit
    let accent: Color

    private func momentumColor(_ momentum: TrendMomentum) -> Color {
        switch momentum {
        case .accelerating: return AmoledPalette.positiveGreen
        case .steady:       return accent
        case .slowing:      return AmoledPalette.warningAmber
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AmoledPalette.warningAmber)
                    .frame(width: 24, height: 24)
                    .background(AmoledPalette.warningAmber.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                Text("Personal Records")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AmoledPalette.primaryText)

                Spacer()

                if let momentum = summary.momentum {
                    let mColor = momentumColor(momentum)
                    HStack(spacing: 4) {
                        Image(systemName: momentum.icon)
                            .font(.system(size: 9, weight: .bold))
                        Text(momentum.label)
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(mColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(mColor.opacity(0.14), in: Capsule())
                }
            }

            HStack(spacing: 10) {
                recordTile(
                    icon: "flame.fill",
                    iconColor: AmoledPalette.positiveGreen,
                    title: summary.isLosingGoal ? "Best 7-Day Drop" : "Best 7-Day Gain",
                    value: summary.personalRecords.best7DayDropKg.map { unit.formatDelta($0, includeUnit: true, decimals: 1) } ?? "—",
                    subtitle: summary.personalRecords.best7DayDropDate.map { $0.formatted(.dateTime.month(.abbreviated).day().year()) } ?? "Need 7+ days"
                )

                let streakDays = summary.personalRecords.longestFavorableTrendDays
                recordTile(
                    icon: "chart.line.downtrend.xyaxis",
                    iconColor: accent,
                    title: summary.isLosingGoal ? "Longest Down Streak" : "Longest Up Streak",
                    value: streakDays > 0 ? formatStreakDuration(days: streakDays) : "—",
                    subtitle: streakDays >= 7 ? "\(streakDays) consecutive days" : "Building streak"
                )
            }
        }
        .amoledCard()
    }

    private func recordTile(icon: String, iconColor: Color, title: String, value: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(iconColor)
                    .padding(.top, 2)
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AmoledPalette.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(value)
                .font(.headline.weight(.bold).monospacedDigit())
                .foregroundStyle(AmoledPalette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(AmoledPalette.mutedText)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    private func formatStreakDuration(days: Int) -> String {
        if days >= 14 {
            let weeks = days / 7
            let rem = days % 7
            return rem == 0 ? "\(weeks) wks" : "\(weeks)w \(rem)d"
        }
        return "\(days) \(days == 1 ? "day" : "days")"
    }
}
