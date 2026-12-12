import SwiftUI

struct PredictionsCard: View {
    let profile: UserProfile
    let summary: TrendSummary
    let unit: WeightUnit
    let accent: Color

    @State private var simulatorDate: Date = Calendar.current.date(byAdding: .day, value: 30, to: Date()) ?? Date()
    @State private var selectedMode: PredictionTab = .eta
    /// Optional hypothetical weekly rate (kg/wk) for "What-If" Date Sim without modifying real data.
    @State private var customSimWeeklyRateKg: Double? = nil

    enum PredictionTab: String, CaseIterable, Identifiable {
        case eta = "ETAs"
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
            case .eta:
                etaSection
            case .simulator:
                simulatorSection
            case .commitment:
                commitmentSection
            }
        }
        .amoledCard()
    }

    // MARK: - ETA Subview with Confidence Range (7d vs 30d)

    @ViewBuilder
    private var etaSection: some View {
        if let pred = summary.predictions, let currentKg = summary.currentTrendWeightKg {
            let paceStatusFallback: String = {
                if abs(pred.effectiveWeeklyRateKg) < 0.03 { return "Pace flat" }
                return pred.isMovingTowardGoal ? "Calculating" : "Off pace"
            }()

            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    etaTile(
                        title: "Next Milestone",
                        targetWeight: summary.nextMilestone.map { unit.format($0.targetWeightKg) } ?? "Achieved",
                        etaDate: pred.nextMilestoneETA,
                        etaRange: pred.nextMilestoneETARange,
                        fallback: summary.nextMilestone == nil ? "Complete!" : paceStatusFallback
                    )

                    etaTile(
                        title: "Final Goal",
                        targetWeight: unit.format(profile.goalWeightKg),
                        etaDate: pred.finalGoalETA,
                        etaRange: pred.finalGoalETARange,
                        fallback: abs(currentKg - profile.goalWeightKg) < 0.1 ? "Goal Reached!" : paceStatusFallback
                    )
                }

                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "info.circle")
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.mutedText)
                        .padding(.top, 1)
                    Text(etaFooterText(pred: pred))
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.secondaryText)
                }
            }
        } else {
            Text("Log at least 2 weigh-ins across multiple days to forecast milestone and goal ETAs.")
                .font(.caption)
                .foregroundStyle(AmoledPalette.secondaryText)
        }
    }

    private func etaFooterText(pred: PredictionSummary) -> String {
        if let r7 = pred.rate7dKg, let r30 = pred.rate30dKg {
            return "Range compares 7d (\(unit.formatRatePerWeek(r7))) vs 30d (\(unit.formatRatePerWeek(r30))) velocity."
        }
        return "Projected at current trend velocity (\(unit.formatRatePerWeek(pred.effectiveWeeklyRateKg)))."
    }

    private func formatDateWindow(_ range: ClosedRange<Date>) -> String {
        let cal = Calendar.current
        let y1 = cal.component(.year, from: range.lowerBound)
        let y2 = cal.component(.year, from: range.upperBound)
        if y1 == y2 {
            let startStr = range.lowerBound.formatted(.dateTime.month(.abbreviated).day())
            let endStr = range.upperBound.formatted(.dateTime.month(.abbreviated).day().year())
            return "Est. \(startStr) – \(endStr)"
        } else {
            let startStr = range.lowerBound.formatted(.dateTime.month(.abbreviated).day().year())
            let endStr = range.upperBound.formatted(.dateTime.month(.abbreviated).day().year())
            return "Est. \(startStr) – \(endStr)"
        }
    }

    private func etaTile(
        title: String,
        targetWeight: String,
        etaDate: Date?,
        etaRange: ClosedRange<Date>?,
        fallback: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AmoledPalette.secondaryText)

            if let date = etaDate {
                Text(date.formatted(.dateTime.month(.abbreviated).day().year()))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(AmoledPalette.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                let days = max(1, Int(ceil(date.timeIntervalSince(Date()) / 86400.0)))
                Text("in \(days)d • \(targetWeight)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(accent)

                if let range = etaRange {
                    Text(formatDateWindow(range))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(AmoledPalette.secondaryText)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                }
            } else {
                Text(fallback)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(AmoledPalette.warningAmber)
                Text("Target: \(targetWeight)")
                    .font(.caption2)
                    .foregroundStyle(AmoledPalette.mutedText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
