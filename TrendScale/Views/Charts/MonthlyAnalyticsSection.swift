import SwiftUI
import Charts

// MARK: - Interactive Month Navigator (< November 2026 ▾ >)

struct MonthNavigatorBar: View {
    let allMonthlyMetrics: [MonthlyMetrics]
    let activeMonthIndex: Int?
    let activeMonthMetrics: MonthlyMetrics?
    let unit: WeightUnit
    let accent: Color
    let onSelectMonth: (Date) -> Void

    var body: some View {
        let idx = activeMonthIndex ?? 0
        let canGoPrev = idx > 0
        let canGoNext = idx < allMonthlyMetrics.count - 1
        let currentTitle = activeMonthMetrics?.fullTitle ?? "Month"

        HStack(spacing: 10) {
            Button {
                guard canGoPrev else { return }
                withAnimation(.easeInOut(duration: 0.2)) {
                    onSelectMonth(allMonthlyMetrics[idx - 1].monthStart)
                }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(canGoPrev ? AmoledPalette.primaryText : AmoledPalette.mutedText.opacity(0.4))
                    .frame(width: 36, height: 36)
                    .background(AmoledPalette.elevatedSurface, in: Circle())
            }
            .disabled(!canGoPrev)
            .buttonStyle(.plain)

            Spacer()

            Menu {
                ForEach(allMonthlyMetrics.reversed()) { m in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            onSelectMonth(m.monthStart)
                        }
                    } label: {
                        Text(m.fullTitle)
                        Text("\(m.daysWeighed) days • \(unit.formatDelta(m.netChangeKg, includeUnit: true, decimals: 1))")
                        if m.id == activeMonthMetrics?.id {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(currentTitle)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AmoledPalette.primaryText)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(accent)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(AmoledPalette.elevatedSurface)
                        .overlay(Capsule().strokeBorder(accent.opacity(0.35), lineWidth: 1))
                )
            }

            Spacer()

            Button {
                guard canGoNext else { return }
                withAnimation(.easeInOut(duration: 0.2)) {
                    onSelectMonth(allMonthlyMetrics[idx + 1].monthStart)
                }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(canGoNext ? AmoledPalette.primaryText : AmoledPalette.mutedText.opacity(0.4))
                    .frame(width: 36, height: 36)
                    .background(AmoledPalette.elevatedSurface, in: Circle())
            }
            .disabled(!canGoNext)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AmoledPalette.cardSurface)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(AmoledPalette.hairline, lineWidth: 1))
        )
    }
}

// MARK: - Monthly Hero Header Card

struct MonthlyHeroHeaderCard: View {
    let month: MonthlyMetrics
    let priorMonth: MonthlyMetrics?
    let isLosingGoal: Bool
    let unit: WeightUnit
    let accent: Color

    var body: some View {
        let comparison = comparisonPillInfo

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(month.fullTitle.uppercased()) TREND")
                        .font(.caption2.weight(.bold))
                        .tracking(1.0)
                        .foregroundStyle(AmoledPalette.secondaryText)

                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(unit.format(month.endTrendKg, includeUnit: false, decimals: 1))
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(AmoledPalette.primaryText)
                        if unit != .st {
                            Text(unit.symbol)
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(accent)
                        }
                    }
                }

                Spacer()

                if let pill = comparison {
                    Text(pill.text)
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(pill.isFavorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            (pill.isFavorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed).opacity(0.16),
                            in: Capsule()
                        )
                        .multilineTextAlignment(.trailing)
                }
            }

            HStack(spacing: 10) {
                compactMonthPill(label: "Month Low", value: unit.format(month.monthLowKg), color: accent)
                compactMonthPill(label: "Month High", value: unit.format(month.monthHighKg), color: AmoledPalette.primaryText)
                let netFav = isLosingGoal ? month.netChangeKg <= 0 : month.netChangeKg >= 0
                compactMonthPill(
                    label: "Net Shift",
                    value: unit.formatDelta(month.netChangeKg, includeUnit: true, decimals: 1),
                    color: netFav ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed
                )
            }
        }
        .amoledCard(padding: 15, cornerRadius: 20)
    }

    private func compactMonthPill(label: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(AmoledPalette.mutedText)
            Text(value)
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private func formatRateDelta(_ kgPerWeek: Double) -> String {
        let converted = unit == .kg ? abs(kgPerWeek) : abs(kgPerWeek) * WeightUnit.lbsPerKg
        let sym = unit == .kg ? "kg/wk" : "lb/wk"
        return String(format: "%.2f %@", converted, sym)
    }

    private var comparisonPillInfo: (text: String, isFavorable: Bool)? {
        guard let prior = priorMonth else { return nil }
        let rateDiff = isLosingGoal
            ? ((-month.weeklyRateKg) - (-prior.weeklyRateKg))
            : (month.weeklyRateKg - prior.weeklyRateKg)

        if abs(rateDiff) < 0.03 {
            return ("vs \(prior.shortLabel): Same pace", true)
        } else if rateDiff > 0 {
            return ("vs \(prior.shortLabel): \(formatRateDelta(rateDiff)) faster", true)
        } else {
            return ("vs \(prior.shortLabel): \(formatRateDelta(rateDiff)) slower", false)
        }
    }
}

// MARK: - Monthly Performance & Comparison Card + 2x2 Grid

struct MonthlyPerformanceCard: View {
    let month: MonthlyMetrics
    let priorMonth: MonthlyMetrics?
    let isLosingGoal: Bool
    let unit: WeightUnit
    let accent: Color

    var body: some View {
        let netFavorable = isLosingGoal ? month.netChangeKg <= 0 : month.netChangeKg >= 0
        let rateFavorable = isLosingGoal ? month.weeklyRateKg <= 0 : month.weeklyRateKg >= 0

        let priorRateSub: String = {
            guard let prior = priorMonth else { return "First tracked month" }
            return "vs \(prior.shortLabel): \(unit.formatRatePerWeek(prior.weeklyRateKg))"
        }()

        let pctSign = month.bodyWeightPctChange > 0.01 ? "+" : ""
        let pctStr = String(format: "%@%.1f%% body wt", pctSign, month.bodyWeightPctChange)

        VStack(alignment: .leading, spacing: 14) {
            SectionCardHeader(
                title: "Monthly Performance & Comparison",
                icon: "calendar.badge.clock",
                accent: accent,
                trailingBadge: month.shortLabel
            )

            // Month-over-Month Banner
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text("\(unit.format(month.startTrendKg, includeUnit: false, decimals: 1)) → \(unit.format(month.endTrendKg, includeUnit: true, decimals: 1))")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(AmoledPalette.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    Spacer(minLength: 4)
                    Text(unit.formatDelta(month.netChangeKg, includeUnit: true, decimals: 1))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(netFavorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed)
                        .lineLimit(1)
                        .fixedSize()
                }

                Text(momBannerText)
                    .font(.caption)
                    .foregroundStyle(AmoledPalette.secondaryText)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [(netFavorable ? AmoledPalette.positiveGreen : accent).opacity(0.16), AmoledPalette.elevatedSurface],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder((netFavorable ? AmoledPalette.positiveGreen : accent).opacity(0.32), lineWidth: 1)
                    )
            )

            // 2x2 Pure Weight & Trend Stat Grid
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                monthlyGridTile(
                    title: isLosingGoal ? "Total Loss" : "Total Change",
                    primaryValue: unit.formatDelta(month.netChangeKg, includeUnit: true, decimals: 1),
                    primaryColor: netFavorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed,
                    subtitle: pctStr
                )

                monthlyGridTile(
                    title: "Month Range",
                    primaryValue: "\(unit.format(month.monthLowKg, includeUnit: false)) – \(unit.format(month.monthHighKg, includeUnit: true))",
                    primaryColor: AmoledPalette.primaryText,
                    subtitle: "Low to High scale"
                )

                monthlyGridTile(
                    title: "Trend Rate",
                    primaryValue: unit.formatRatePerWeek(month.weeklyRateKg),
                    primaryColor: rateFavorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed,
                    subtitle: priorRateSub
                )

                monthlyGridTile(
                    title: "Tracking Consistency",
                    primaryValue: "\(month.daysWeighed) / \(month.totalDaysInMonth) days",
                    primaryColor: accent,
                    subtitle: "Avg fluct ±\(unit.format(month.avgFluctuationKg, includeUnit: true, decimals: 2))"
                )
            }
        }
        .amoledCard()
    }

    private func formatRateDelta(_ kgPerWeek: Double) -> String {
        let converted = unit == .kg ? abs(kgPerWeek) : abs(kgPerWeek) * WeightUnit.lbsPerKg
        let sym = unit == .kg ? "kg/wk" : "lb/wk"
        return String(format: "%.2f %@", converted, sym)
    }

    private var momBannerText: String {
        let curRateStr = unit.formatRatePerWeek(month.weeklyRateKg)
        guard let prior = priorMonth else {
            return "First recorded month • Pace: \(curRateStr)"
        }
        let priorRateStr = unit.formatRatePerWeek(prior.weeklyRateKg)
        let rateDiff = isLosingGoal
            ? ((-month.weeklyRateKg) - (-prior.weeklyRateKg))
            : (month.weeklyRateKg - prior.weeklyRateKg)

        if abs(rateDiff) < 0.03 {
            return "Pace: \(curRateStr) vs \(prior.shortLabel) (\(priorRateStr)) • Matching pace"
        } else if rateDiff > 0 {
            return "Pace: \(curRateStr) vs \(prior.shortLabel) (\(priorRateStr)) • \(formatRateDelta(rateDiff)) faster"
        } else {
            return "Pace: \(curRateStr) vs \(prior.shortLabel) (\(priorRateStr)) • \(formatRateDelta(rateDiff)) slower"
        }
    }

    private func monthlyGridTile(title: String, primaryValue: String, primaryColor: Color, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AmoledPalette.secondaryText)

            Text(primaryValue)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(primaryColor)
                .lineLimit(1)
                .minimumScaleFactor(0.68)

            Text(subtitle)
                .font(.caption2.monospacedDigit())
                .foregroundStyle(AmoledPalette.mutedText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}

// MARK: - Monthly Weight Change Comparison Bar Chart

struct MonthlyComparisonBarChartCard: View {
    let bars: [MonthlyMetrics]
    let selectedMonthId: String?
    @Binding var selectedBarKey: String?
    let isLosingGoal: Bool
    let unit: WeightUnit
    let accent: Color

    var body: some View {
        let unitSym = unit == .kg ? "kg" : "lbs"

        VStack(alignment: .leading, spacing: 14) {
            SectionCardHeader(
                title: isLosingGoal ? "Monthly Weight Loss Comparison" : "Monthly Weight Change Comparison",
                icon: "chart.bar.fill",
                accent: accent,
                trailingBadge: "Tap a bar"
            )
            .padding(.top, 2)

            Chart {
                RuleMark(y: .value("Zero", 0))
                    .foregroundStyle(AmoledPalette.hairline)
                    .lineStyle(StrokeStyle(lineWidth: 1))

                ForEach(bars) { m in
                    // Signed net monthly trend change: negative = lost, positive = gained
                    let barVal = unit == .kg ? m.netChangeKg : m.netChangeKg * WeightUnit.lbsPerKg
                    let isSelected = m.id == selectedMonthId
                    let isFavorable = isLosingGoal ? (m.netChangeKg <= 0) : (m.netChangeKg >= 0)
                    let signPrefix = barVal > 0.05 ? "+" : ""

                    BarMark(
                        x: .value("Month", m.barAxisLabel),
                        y: .value("Change", barVal)
                    )
                    .foregroundStyle(
                        isSelected
                            ? accent
                            : (isFavorable ? AmoledPalette.positiveGreen.opacity(0.55) : AmoledPalette.negativeRed.opacity(0.60))
                    )
                    .cornerRadius(6)
                    .annotation(position: barVal >= 0 ? .top : .bottom, alignment: .center) {
                        Text(String(format: "%@%.1f", signPrefix, barVal))
                            .font(.system(size: 10, weight: isSelected ? .bold : .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? AmoledPalette.primaryText : AmoledPalette.secondaryText)
                    }
                }
            }
            .chartXSelection(value: $selectedBarKey)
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
                AxisMarks { _ in
                    AxisValueLabel()
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AmoledPalette.secondaryText)
                }
            }
            .frame(height: 190)

            Text(isLosingGoal
                 ? "Signed monthly net trend change (\(unitSym)). Green bars below zero show weight lost; red bars above zero show weight gained. Tap any bar to inspect."
                 : "Signed monthly net trend change (\(unitSym)). Green bars above zero show weight gained; red bars below zero show weight lost. Tap any bar to inspect.")
                .font(.caption2)
                .foregroundStyle(AmoledPalette.mutedText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .amoledCard()
        .padding(.top, 4)
    }
}

// MARK: - Month-by-Month Progress Breakdown List

struct MonthlyProgressListCard: View {
    let months: [MonthlyMetrics]
    let activeMonthId: String?
    let isMonthlyMode: Bool
    let isLosingGoal: Bool
    let unit: WeightUnit
    let accent: Color
    let onSelectMonth: (MonthlyMetrics) -> Void

    @State private var showAllMonths: Bool = false

    private var currentCalendarMonthKey: String {
        TrendEngine.monthKey(for: Date())
    }

    private var orderedMonths: [MonthlyMetrics] {
        Array(months.reversed())
    }

    private var visibleMonths: [MonthlyMetrics] {
        if showAllMonths || orderedMonths.count <= 6 {
            return orderedMonths
        }
        return Array(orderedMonths.prefix(6))
    }

    var body: some View {
        if !orderedMonths.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionCardHeader(
                    title: "Monthly Progress",
                    icon: "calendar",
                    accent: accent,
                    trailingBadge: "\(orderedMonths.count) \(orderedMonths.count == 1 ? "Month" : "Months")"
                )

                VStack(spacing: 0) {
                    ForEach(Array(visibleMonths.enumerated()), id: \.element.id) { idx, month in
                        let isSelected = isMonthlyMode && month.id == activeMonthId
                        let isCurrentMonth = month.id == currentCalendarMonthKey
                        let favorable = isLosingGoal ? month.netChangeKg <= 0 : month.netChangeKg >= 0
                        let deltaColor: Color = abs(month.netChangeKg) < 0.04
                            ? AmoledPalette.primaryText
                            : (favorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed)

                        Button {
                            onSelectMonth(month)
                        } label: {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(month.fullTitle)
                                            .font(.subheadline.weight(isSelected ? .bold : .semibold))
                                            .foregroundStyle(isSelected ? accent : AmoledPalette.primaryText)

                                        if isCurrentMonth {
                                            Text("So far")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundStyle(accent)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(accent.opacity(0.14), in: Capsule())
                                        }
                                    }

                                    Text("\(month.daysWeighed) \(month.daysWeighed == 1 ? "weigh-in" : "weigh-ins")")
                                        .font(.caption2)
                                        .foregroundStyle(AmoledPalette.mutedText)
                                }

                                Spacer()

                                Text(unit.formatDelta(month.netChangeKg, includeUnit: true, decimals: 1))
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(deltaColor)

                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(isSelected ? accent : AmoledPalette.mutedText)
                            }
                            .padding(.vertical, 10)
                            .padding(.horizontal, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isSelected ? accent.opacity(0.10) : Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if idx < visibleMonths.count - 1 {
                            Divider()
                                .overlay(AmoledPalette.hairline)
                                .padding(.horizontal, 10)
                        }
                    }
                }
                .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                if orderedMonths.count > 6 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showAllMonths.toggle()
                        }
                    } label: {
                        HStack {
                            Text(showAllMonths ? "Show Recent Months" : "Show All \(orderedMonths.count) Months")
                                .font(.caption.weight(.semibold))
                            Spacer()
                            Image(systemName: showAllMonths ? "chevron.up" : "chevron.down")
                                .font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(accent)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 12)
                        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .amoledCard()
        }
    }
}
