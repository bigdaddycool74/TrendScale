import SwiftUI

struct PredictionsCard: View {
    let profile: UserProfile
    let summary: TrendSummary
    let unit: WeightUnit
    let accent: Color

    @State private var simulatorDate: Date = Calendar.current.date(byAdding: .day, value: 30, to: Date()) ?? Date()
    @State private var selectedMode: PredictionTab = .eta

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
                accent: accent,
                trailingBadge: "Deluxe"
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

    // MARK: - ETA Subview

    @ViewBuilder
    private var etaSection: some View {
        if let pred = summary.predictions, let currentKg = summary.currentTrendWeightKg {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    etaTile(
                        title: "Next Milestone",
                        targetWeight: summary.nextMilestone.map { unit.format($0.targetWeightKg) } ?? "Achieved",
                        etaDate: pred.nextMilestoneETA,
                        fallback: summary.nextMilestone == nil ? "Complete!" : (pred.isMovingTowardGoal ? "Calculating" : "Off pace")
                    )

                    etaTile(
                        title: "Final Goal",
                        targetWeight: unit.format(profile.goalWeightKg),
                        etaDate: pred.finalGoalETA,
                        fallback: abs(currentKg - profile.goalWeightKg) < 0.1 ? "Goal Reached!" : (pred.isMovingTowardGoal ? "Calculating" : "Off pace")
                    )
                }

                HStack {
                    Image(systemName: "info.circle")
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.mutedText)
                    Text("Projected at current trend velocity (\(unit.formatRatePerWeek(pred.effectiveWeeklyRateKg))).")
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

    private func etaTile(title: String, targetWeight: String, etaDate: Date?, fallback: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AmoledPalette.secondaryText)

            if let date = etaDate {
                Text(date.formatted(.dateTime.month(.abbreviated).day().year()))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                let days = max(1, Int(ceil(date.timeIntervalSince(Date()) / 86400.0)))
                Text("in \(days)d • \(targetWeight)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(accent)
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

    // MARK: - Interactive Date Simulator

    @ViewBuilder
    private var simulatorSection: some View {
        if let pred = summary.predictions, let currentKg = summary.currentTrendWeightKg {
            let projectedKg = TrendEngine.projectWeight(
                from: currentKg,
                weeklyRateKg: pred.effectiveWeeklyRateKg,
                targetDate: simulatorDate
            )
            let deltaKg = projectedKg - currentKg

            VStack(alignment: .leading, spacing: 12) {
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

                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Projected Trend Weight")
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

                // Quick preset horizon buttons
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
            }
        } else {
            Text("Log at least 2 weigh-ins to run future date simulations.")
                .font(.caption)
                .foregroundStyle(AmoledPalette.secondaryText)
        }
    }

    // MARK: - Commitment Mode

    @ViewBuilder
    private var commitmentSection: some View {
        if let currentKg = summary.currentTrendWeightKg {
            let targetDate = commitmentBinding.wrappedValue
            let daysRemaining = max(1.0, targetDate.timeIntervalSince(Date()) / 86400.0)
            let weeksRemaining = daysRemaining / 7.0
            let remainingKg = profile.goalWeightKg - currentKg
            let requiredRateKgPerWk = remainingKg / weeksRemaining
            let currentRate = summary.predictions?.effectiveWeeklyRateKg ?? 0.0

            let onTrack: Bool = summary.isLosingGoal
                ? (currentRate <= requiredRateKgPerWk + 0.02)
                : (currentRate >= requiredRateKgPerWk - 0.02)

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
                            .foregroundStyle(.white)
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
}
