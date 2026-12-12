import SwiftUI

struct WeeklyRateCard: View {
    let summary: TrendSummary
    let unit: WeightUnit
    let accent: Color

    @State private var showExpandedDetails: Bool = false

    private func momentumColor(_ momentum: TrendMomentum) -> Color {
        switch momentum {
        case .accelerating: return AmoledPalette.positiveGreen
        case .steady:       return accent
        case .slowing:      return AmoledPalette.warningAmber
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Card Header + Momentum Badge
            HStack(spacing: 8) {
                Image(systemName: "gauge.with.dots.needle.67percent")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 24, height: 24)
                    .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                Text("Weekly Rate")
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

            // Primary 7-Day & 30-Day Tiles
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

            // Expandable Multi-Window Pace (7D / 14D / 30D / 90D) + Personal Records
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showExpandedDetails.toggle()
                }
            } label: {
                HStack {
                    Text(showExpandedDetails ? "Hide Multi-Window Pace & Records" : "Multi-Window Pace & Records")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Image(systemName: showExpandedDetails ? "chevron.up" : "chevron.down")
                        .font(.caption2.weight(.bold))
                }
                .foregroundStyle(accent)
                .padding(.vertical, 8)
                .padding(.horizontal, 12)
                .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)

            if showExpandedDetails {
                VStack(alignment: .leading, spacing: 10) {
                    // 4-Column Multi-Window Pace Strip
                    HStack(spacing: 8) {
                        compactWindowCell(label: "7D", rateKg: summary.weeklyRate7dKg)
                        compactWindowCell(label: "14D", rateKg: summary.weeklyRate14dKg)
                        compactWindowCell(label: "30D", rateKg: summary.weeklyRate30dKg)
                        compactWindowCell(label: "90D", rateKg: summary.weeklyRate90dKg)
                    }

                    // Personal Records Compact Row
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
                            title: summary.isLosingGoal ? "Longest Downward Trend" : "Longest Upward Trend",
                            value: streakDays > 0 ? formatStreakDuration(days: streakDays) : "—",
                            subtitle: streakDays >= 7 ? "\(streakDays) consecutive days" : "Building streak"
                        )
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .amoledCard()
    }

    private func rateColor(for rateKgPerWeek: Double?) -> Color {
        guard let rate = rateKgPerWeek else { return AmoledPalette.mutedText }
        if abs(rate) < 0.03 { return AmoledPalette.primaryText }
        let favorable = summary.isLosingGoal ? rate < 0 : rate > 0
        return favorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed
    }

    private func rateTile(title: String, subtitle: String, rateKgPerWeek: Double?) -> some View {
        let color = rateColor(for: rateKgPerWeek)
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

    private func compactWindowCell(label: String, rateKg: Double?) -> some View {
        let color = rateColor(for: rateKg)
        let formatted: String = {
            guard let r = rateKg else { return "—" }
            let val = unit == .kg ? r : r * WeightUnit.lbsPerKg
            let sign = val > 0.005 ? "+" : ""
            return String(format: "%@%.2f", sign, val)
        }()

        return VStack(spacing: 3) {
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(AmoledPalette.mutedText)
            Text(formatted)
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(unit == .kg ? "kg/wk" : "lb/wk")
                .font(.system(size: 8.5, weight: .medium))
                .foregroundStyle(AmoledPalette.mutedText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func recordTile(icon: String, iconColor: Color, title: String, value: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(iconColor)
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(AmoledPalette.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(AmoledPalette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(AmoledPalette.mutedText)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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
