import SwiftUI

struct PredictionsCard: View {
    let profile: UserProfile
    let summary: TrendSummary
    let unit: WeightUnit
    let accent: Color

    @State private var simulatorDate: Date = Calendar.current.date(byAdding: .day, value: 30, to: Date()) ?? Date()
    @State private var selectedMode: PredictionTab = .forecast
    /// Optional hypothetical weekly rate (kg/wk) for "What-If" Date Sim without modifying real data.
    @State private var customSimWeeklyRateKg: Double? = nil

    enum PredictionTab: String, CaseIterable, Identifiable {
        case forecast = "Forecast"
        case simulator = "Date Sim"
        case commitment = "Commit"
        var id: String { rawValue }
    }

    private var commitmentBinding: Binding<Date> {
        Binding(
            get: {
                profile.commitmentTargetDate
                    ?? Calendar.current.date(byAdding: .day, value: 90, to: Date())
                    ?? Date()
            },
            set: { newDate in
                profile.commitmentTargetDate = newDate
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionCardHeader(
                title: "Predictions",
                icon: "wand.and.stars",
                accent: accent
            )

            Picker("Prediction View", selection: $selectedMode) {
                ForEach(PredictionTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)

            switch selectedMode {
            case .forecast:
                forecastSection
            case .simulator:
                simulatorSection
            case .commitment:
                commitmentSection
            }
        }
        .amoledCard()
    }

    // MARK: - Forecast Subview (Compact Pace Bar + Clean Horizontal Rows)

    @ViewBuilder
    private var forecastSection: some View {
        if let pred = summary.predictions, let currentKg = summary.currentTrendWeightKg {
            let paceFallback: String = abs(pred.effectiveWeeklyRateKg) < 0.03 ? "Pace flat" : "Off pace"
            let goalReached = abs(currentKg - profile.goalWeightKg) < 0.1
            let fourWeeksDate = Calendar.current.date(byAdding: .day, value: 28, to: Date()) ?? Date().addingTimeInterval(28 * 86400)
            let projected4WkKg = TrendEngine.projectWeight(
                from: currentKg,
                weeklyRateKg: pred.effectiveWeeklyRateKg,
                targetDate: fourWeeksDate
            )

            VStack(spacing: 12) {
                // Compact Pace Summary Bar
                HStack(spacing: 7) {
                    Image(systemName: "bolt.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AmoledPalette.primaryText)

                    Text(paceSummaryBarText(pred: pred))
                        .font(.caption.weight(.medium).monospacedDigit())
                        .foregroundStyle(AmoledPalette.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(AmoledPalette.elevatedSurface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(AmoledPalette.hairline, lineWidth: 1)
                        )
                )

                // Clean Horizontal Forecast Rows
                VStack(spacing: 0) {
                    if let nextM = summary.nextMilestone {
                        forecastRow(
                            primaryLeft: unit.format(nextM.targetWeightKg, includeUnit: true, decimals: 1),
                            secondaryLeft: "Milestone \(nextM.index)",
                            etaDate: pred.nextMilestoneETA,
                            fallbackTitle: paceFallback,
                            fallbackColor: AmoledPalette.warningAmber
                        )

                        Divider().overlay(AmoledPalette.hairline)
                    }

                    forecastRow(
                        primaryLeft: unit.format(profile.goalWeightKg, includeUnit: true, decimals: 1),
                        secondaryLeft: "Goal Weight",
                        etaDate: goalReached ? nil : pred.finalGoalETA,
                        fallbackTitle: goalReached ? "Goal Reached!" : paceFallback,
                        fallbackColor: goalReached ? AmoledPalette.positiveGreen : AmoledPalette.warningAmber
                    )

                    Divider().overlay(AmoledPalette.hairline)

                    forecastRow(
                        primaryLeft: unit.format(projected4WkKg, includeUnit: true, decimals: 1),
                        secondaryLeft: "In 4 Weeks",
                        etaDate: fourWeeksDate,
                        fallbackTitle: "",
                        fallbackColor: AmoledPalette.secondaryText,
                        fixedDays: 28
                    )
                }
            }
        } else {
            Text("Log at least 2 weigh-ins across multiple days to forecast milestone and goal ETAs.")
                .font(.caption)
                .foregroundStyle(AmoledPalette.secondaryText)
        }
    }

    private func compactRateNumber(_ kgPerWeek: Double) -> String {
        let val = unit == .kg ? kgPerWeek : kgPerWeek * WeightUnit.lbsPerKg
        let sign = val > 0.005 ? "+" : ""
        return String(format: "%@%.2f", sign, val)
    }

    private func paceSummaryBarText(pred: PredictionSummary) -> String {
        let currentStr = unit.formatRatePerWeek(pred.effectiveWeeklyRateKg)
        if let r7 = pred.rate7dKg, let r30 = pred.rate30dKg {
            return "Current Pace: \(currentStr) (7d: \(compactRateNumber(r7)) • 30d: \(compactRateNumber(r30)))"
        }
        return "Current Pace: \(currentStr)"
    }

    private func formatForecastDate(_ date: Date) -> String {
        let daysAhead = date.timeIntervalSince(Date()) / 86400.0
        if daysAhead > 300 {
            return date.formatted(.dateTime.month(.abbreviated).day().year())
        }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    private func forecastRow(
        primaryLeft: String,
        secondaryLeft: String,
        etaDate: Date?,
        fallbackTitle: String,
        fallbackColor: Color,
        fixedDays: Int? = nil
    ) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(primaryLeft)
                    .font(.headline.weight(.bold).monospacedDigit())
                    .foregroundStyle(AmoledPalette.primaryText)
                Text(secondaryLeft)
                    .font(.caption)
                    .foregroundStyle(AmoledPalette.secondaryText)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                if let date = etaDate {
                    let days = fixedDays ?? max(1, Int(ceil(date.timeIntervalSince(Date()) / 86400.0)))
                    Text(formatForecastDate(date))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AmoledPalette.primaryText)
                    Text("in \(days)d")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AmoledPalette.secondaryText)
                } else {
                    Text(fallbackTitle)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(fallbackColor)
                }
            }
        }
        .padding(.vertical, 10)
    }

    // MARK: - Interactive "What-If" Pace & Date Simulator

    private var pacePresetStepsKg: [(label: String, rateKg: Double)] {
        let sign: Double = summary.isLosingGoal ? -1.0 : 1.0
        let signChar = summary.isLosingGoal ? "-" : "+"
        if unit == .kg {
            return [0.25, 0.5, 0.75, 1.0].map { step in
                let formatted = step.truncatingRemainder(dividingBy: 0.5) == 0
                    ? String(format: "%.1f", step)
                    : String(format: "%.2f", step)
                return ("\(signChar)\(formatted)", sign * step)
            }
        } else {
            return [0.5, 1.0, 1.5, 2.0].map { lbsStep in
                let formatted = lbsStep.truncatingRemainder(dividingBy: 1.0) == 0
                    ? String(format: "%.0f", lbsStep)
                    : String(format: "%.1f", lbsStep)
                return ("\(signChar)\(formatted) lb", sign * WeightUnit.lbs.toKg(lbsStep))
            }
        }
    }

    @ViewBuilder
    private var simulatorSection: some View {
        if let pred = summary.predictions, let currentKg = summary.currentTrendWeightKg {
            let activeSimRateKg = customSimWeeklyRateKg ?? pred.effectiveWeeklyRateKg
            let projectedKg = TrendEngine.projectWeight(
                from: currentKg,
                weeklyRateKg: activeSimRateKg,
                targetDate: simulatorDate
            )
            let deltaKg = projectedKg - currentKg
            let sliderRange: ClosedRange<Double> = summary.isLosingGoal ? (-1.5...0.5) : (-0.5...1.5)
            let sliderBinding = Binding<Double>(
                get: { min(sliderRange.upperBound, max(sliderRange.lowerBound, activeSimRateKg)) },
                set: { customSimWeeklyRateKg = $0 }
            )

            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Text("What will I weigh on")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AmoledPalette.secondaryText)

                    Spacer()

                    DatePicker(
                        "Target Date",
                        selection: $simulatorDate,
                        in: Date()...,
                        displayedComponents: .date
                    )
                    .labelsHidden()
                    .tint(accent)
                }

                // Projected Weight Readout
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(customSimWeeklyRateKg == nil ? "Projected (Current Pace)" : "What-If Projection")
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.mutedText)
                        Text(unit.format(projectedKg, includeUnit: true, decimals: 1))
                            .font(.title2.weight(.bold).monospacedDigit())
                            .foregroundStyle(accent)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Change from Today")
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.mutedText)
                        Text(unit.formatDelta(deltaKg, includeUnit: true, decimals: 1))
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(
                                (summary.isLosingGoal ? deltaKg <= 0 : deltaKg >= 0)
                                    ? AmoledPalette.positiveGreen
                                    : AmoledPalette.negativeRed
                            )
                    }
                }
                .padding(12)
                .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                // Quick Horizon Buttons
                HStack(spacing: 8) {
                    ForEach([(30, "30D"), (60, "60D"), (90, "90D"), (180, "6M")], id: \.0) { days, label in
                        Button(label) {
                            if let d = Calendar.current.date(byAdding: .day, value: days, to: Date()) {
                                simulatorDate = d
                            }
                        }
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(accent.opacity(0.12), in: Capsule())
                    }
                }

                // Hypothetical Weekly Pace Controls
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Hypothetical Pace")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AmoledPalette.secondaryText)
                        Spacer()
                        Text(unit.formatRatePerWeek(activeSimRateKg))
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(customSimWeeklyRateKg == nil ? AmoledPalette.primaryText : accent)
                    }

                    HStack(spacing: 6) {
                        let isCurrentSelected = customSimWeeklyRateKg == nil
                        Button("Actual") {
                            customSimWeeklyRateKg = nil
                        }
                        .font(.system(size: 10, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(isCurrentSelected ? .black : AmoledPalette.secondaryText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(isCurrentSelected ? accent : AmoledPalette.subtleFill, in: Capsule())

                        ForEach(pacePresetStepsKg, id: \.label) { preset in
                            let isSelected = customSimWeeklyRateKg.map { abs($0 - preset.rateKg) < 0.02 } ?? false
                            Button(preset.label) {
                                customSimWeeklyRateKg = preset.rateKg
                            }
                            .font(.system(size: 10, weight: .bold).monospacedDigit())
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .foregroundStyle(isSelected ? .black : AmoledPalette.secondaryText)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(isSelected ? accent : AmoledPalette.subtleFill, in: Capsule())
                        }
                    }

                    Slider(value: sliderBinding, in: sliderRange, step: 0.05)
                        .tint(accent)
                }
                .padding(11)
                .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        } else {
            Text("Log at least 2 weigh-ins to run future date simulations.")
                .font(.caption)
                .foregroundStyle(AmoledPalette.secondaryText)
        }
    }

    // MARK: - Commitment Mode with Actionable Pace Gap Guidance

    @ViewBuilder
    private var commitmentSection: some View {
        if let currentKg = summary.currentTrendWeightKg {
            let targetDate = commitmentBinding.wrappedValue
            let daysRemaining = max(1.0, targetDate.timeIntervalSince(Date()) / 86400.0)
            let weeksRemaining = daysRemaining / 7.0
            let remainingKg = profile.goalWeightKg - currentKg
            let requiredRateKgPerWk = remainingKg / weeksRemaining
            let rate30d = summary.weeklyRate30dKg ?? summary.predictions?.effectiveWeeklyRateKg ?? 0.0
            let rate7d = summary.weeklyRate7dKg

            let onTrack: Bool = summary.isLosingGoal
                ? (rate30d <= requiredRateKgPerWk + 0.02)
                : (rate30d >= requiredRateKgPerWk - 0.02)

            let guidance = buildPaceGapGuidance(
                requiredRateKg: requiredRateKgPerWk,
                rate7dKg: rate7d,
                rate30dKg: summary.weeklyRate30dKg
            )

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Commit to Goal by")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AmoledPalette.secondaryText)
                        Text("Goal: \(unit.format(profile.goalWeightKg))")
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.mutedText)
                    }
                    Spacer()
                    DatePicker(
                        "Commitment Date",
                        selection: commitmentBinding,
                        in: (Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date())...,
                        displayedComponents: .date
                    )
                    .labelsHidden()
                    .tint(accent)
                }

                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Required Weekly Rate")
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.mutedText)
                        Text(unit.formatRatePerWeek(requiredRateKgPerWk))
                            .font(.title3.weight(.bold).monospacedDigit())
                            .foregroundStyle(AmoledPalette.primaryText)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 3) {
                        Text(onTrack ? "ON TRACK" : "PACE GAP")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                (onTrack ? AmoledPalette.positiveGreen : AmoledPalette.warningAmber),
                                in: Capsule()
                            )

                        Text("\(Int(ceil(weeksRemaining))) wks left")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(AmoledPalette.secondaryText)
                    }
                }
                .padding(12)
                .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                // Actionable 7d vs 30d Pace Gap Guidance
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: guidance.icon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(guidance.tint)
                        .padding(.top, 1)

                    Text(guidance.message)
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(guidance.tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 11, style: .continuous))

                if abs(requiredRateKgPerWk) > 1.0 {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.warningAmber)
                        Text("Aggressive pace (>1.0 kg/wk). Consider choosing a later date for sustainable progress.")
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.warningAmber)
                    }
                }
            }
        } else {
            Text("Add weigh-ins to activate Commitment Mode.")
                .font(.caption)
                .foregroundStyle(AmoledPalette.secondaryText)
        }
    }

    private func formatRateMagnitude(_ kgPerWeek: Double) -> String {
        let absKg = abs(kgPerWeek)
        let converted = unit == .kg ? absKg : absKg * WeightUnit.lbsPerKg
        let sym = unit == .kg ? "kg/wk" : "lbs/wk"
        return String(format: "%.2f %@", converted, sym)
    }

    private func buildPaceGapGuidance(
        requiredRateKg: Double,
        rate7dKg: Double?,
        rate30dKg: Double?
    ) -> (icon: String, tint: Color, message: String) {
        let isAhead: (Double) -> Bool = { actual in
            summary.isLosingGoal ? (actual <= requiredRateKg + 0.02) : (actual >= requiredRateKg - 0.02)
        }

        switch (rate7dKg, rate30dKg) {
        case let (r7?, r30?):
            let ahead7 = isAhead(r7)
            let ahead30 = isAhead(r30)
            let gap30 = abs(requiredRateKg - r30)
            let gap7 = abs(requiredRateKg - r7)

            if ahead7 && ahead30 {
                return (
                    "checkmark.circle.fill",
                    AmoledPalette.positiveGreen,
                    "Both your 7d pace (\(unit.formatRatePerWeek(r7))) and 30d trend (\(unit.formatRatePerWeek(r30))) are ahead of your required rate."
                )
            } else if ahead7 && !ahead30 {
                return (
                    "bolt.fill",
                    AmoledPalette.positiveGreen,
                    "Your 7d pace (\(unit.formatRatePerWeek(r7))) is already ahead of target by \(formatRateMagnitude(gap7)); 30d trend (\(unit.formatRatePerWeek(r30))) trails by \(formatRateMagnitude(gap30))."
                )
            } else if !ahead7 && ahead30 {
                return (
                    "gauge.with.dots.needle.33percent",
                    AmoledPalette.warningAmber,
                    "Your 30d trend (\(unit.formatRatePerWeek(r30))) is on track, but your recent 7d pace (\(unit.formatRatePerWeek(r7))) needs \(formatRateMagnitude(gap7)) more."
                )
            } else {
                return (
                    "arrow.up.right.circle.fill",
                    AmoledPalette.warningAmber,
                    "Need \(formatRateMagnitude(gap30)) faster vs 30d trend (\(unit.formatRatePerWeek(r30))) and \(formatRateMagnitude(gap7)) faster vs 7d pace (\(unit.formatRatePerWeek(r7)))."
                )
            }

        case let (r7?, nil):
            let gap = abs(requiredRateKg - r7)
            if isAhead(r7) {
                return ("checkmark.circle.fill", AmoledPalette.positiveGreen, "Your 7d pace (\(unit.formatRatePerWeek(r7))) is ahead of target by \(formatRateMagnitude(gap)).")
            } else {
                return ("arrow.up.right.circle.fill", AmoledPalette.warningAmber, "Need \(formatRateMagnitude(gap)) faster than your current 7d pace (\(unit.formatRatePerWeek(r7))).")
            }

        case let (nil, r30?):
            let gap = abs(requiredRateKg - r30)
            if isAhead(r30) {
                return ("checkmark.circle.fill", AmoledPalette.positiveGreen, "Your 30d trend (\(unit.formatRatePerWeek(r30))) is ahead of target by \(formatRateMagnitude(gap)).")
            } else {
                return ("arrow.up.right.circle.fill", AmoledPalette.warningAmber, "Need \(formatRateMagnitude(gap)) faster than your 30d trend (\(unit.formatRatePerWeek(r30))).")
            }

        default:
            return ("info.circle", accent, "Log a few more days of weigh-ins to compare your 7d and 30d velocity against this target.")
        }
    }
}
