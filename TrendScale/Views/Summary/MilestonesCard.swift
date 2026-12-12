import SwiftUI

/// Happy Scale-inspired Radial Milestone Progress Card with a 240° open-bottom arc,
/// 3 clean stat rows, a horizontal milestone bead bar, and a modal sheet for all milestones.
struct MilestonesCard: View {
    let summary: TrendSummary
    let unit: WeightUnit
    let accent: Color

    @State private var showingAllMilestonesSheet: Bool = false

    private var completedCount: Int {
        summary.milestones.filter(\.isCompleted).count
    }

    private var activeMilestone: WeightMilestone? {
        summary.milestones.first(where: \.isCurrent) ?? summary.milestones.last
    }

    private var cardTitle: String {
        summary.isLosingGoal ? "Weight Loss Progress" : "Goal Progress"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Card Header with Expand/List button
            HStack(spacing: 8) {
                Image(systemName: "flag.checkered.2.crossed")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 24, height: 24)
                    .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                Text(cardTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AmoledPalette.primaryText)

                Spacer()

                if !summary.milestones.isEmpty {
                    Button {
                        showingAllMilestonesSheet = true
                    } label: {
                        Image(systemName: "list.bullet")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(AmoledPalette.secondaryText)
                            .frame(width: 30, height: 30)
                            .background(AmoledPalette.elevatedSurface, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("View all milestones")
                }
            }

            // Optional New-Low / Milestone Celebration Banner
            if summary.isNewLowRecord || summary.newlyAchievedMilestone != nil {
                celebrationBanner
            }

            if let active = activeMilestone, let currentKg = summary.latestRawWeightKg ?? summary.currentTrendWeightKg {
                let allDone = completedCount == summary.milestones.count
                let progress = allDone ? 1.0 : max(0.0, min(1.0, active.progress))
                let remainingKg = max(0.0, abs(currentKg - active.targetWeightKg))

                // Centerpiece 240° Open-Bottom Radial Gauge
                radialGauge(
                    milestone: active,
                    allDone: allDone,
                    progress: progress
                )
                .frame(maxWidth: .infinity)
                .padding(.top, 2)

                // 3 Clean Horizontally Separated Stat Rows
                VStack(spacing: 0) {
                    statRow(
                        value: unit.format(currentKg, includeUnit: true, decimals: 1),
                        label: "CURRENT WEIGHT",
                        valueColor: AmoledPalette.primaryText
                    )
                    Divider().overlay(AmoledPalette.hairline)
                    statRow(
                        value: "\(Int((progress * 100).rounded()))%",
                        label: "COMPLETE",
                        valueColor: allDone ? AmoledPalette.positiveGreen : accent
                    )
                    Divider().overlay(AmoledPalette.hairline)
                    statRow(
                        value: allDone ? "Goal Met!" : unit.format(remainingKg, includeUnit: true, decimals: 1),
                        label: "TO GO",
                        valueColor: allDone ? AmoledPalette.positiveGreen : AmoledPalette.primaryText
                    )
                }
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(AmoledPalette.elevatedSurface)
                )

                // Bottom Milestone Bead Bar + Caption
                VStack(spacing: 8) {
                    milestoneBeadBar
                    Text("\(completedCount) OF \(summary.milestones.count) MILESTONES COMPLETED")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.9)
                        .foregroundStyle(AmoledPalette.secondaryText)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 2)
            } else {
                Text("Set a Goal Weight different from your Starting Weight in Settings to unlock incremental mini-goals.")
                    .font(.caption)
                    .foregroundStyle(AmoledPalette.secondaryText)
            }
        }
        .amoledCard(padding: 18, cornerRadius: 22)
        .sheet(isPresented: $showingAllMilestonesSheet) {
            AllMilestonesSheet(
                title: cardTitle,
                summary: summary,
                unit: unit,
                accent: accent
            )
        }
    }

    // MARK: - 240° Open-Bottom Radial Gauge

    private func radialGauge(milestone: WeightMilestone, allDone: Bool, progress: Double) -> some View {
        let arcFraction: CGFloat = 240.0 / 360.0
        let fillFraction: CGFloat = arcFraction * CGFloat(max(0.02, progress))
        let gaugeColor: Color = allDone ? AmoledPalette.positiveGreen : accent

        return ZStack {
            // Background Track Arc (240°, open at bottom)
            Circle()
                .trim(from: 0, to: arcFraction)
                .stroke(
                    AmoledPalette.subtleFill,
                    style: StrokeStyle(lineWidth: 16, lineCap: .round)
                )
                .rotationEffect(.degrees(150))

            // Active Progress Arc
            Circle()
                .trim(from: 0, to: fillFraction)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [gaugeColor.opacity(0.75), gaugeColor]),
                        center: .center,
                        startAngle: .degrees(0),
                        endAngle: .degrees(240)
                    ),
                    style: StrokeStyle(lineWidth: 16, lineCap: .round)
                )
                .rotationEffect(.degrees(150))
                .shadow(color: gaugeColor.opacity(0.45), radius: 8, x: 0, y: 0)

            // Center Typography Stack
            VStack(spacing: 4) {
                Text(allDone ? "FINAL GOAL" : "MILESTONE \(milestone.index)")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.1)
                    .foregroundStyle(gaugeColor)

                Text(unit.format(milestone.targetWeightKg, includeUnit: true, decimals: 1))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(AmoledPalette.primaryText)
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)

                Text(Date().formatted(.dateTime.month(.abbreviated).day().year()))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(AmoledPalette.secondaryText)
            }
            .padding(.top, 8)
        }
        .frame(width: 196, height: 184)
    }

    // MARK: - Horizontal Stat Row

    private func statRow(value: String, label: String, valueColor: Color) -> some View {
        HStack {
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(valueColor)
            Spacer()
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .tracking(1.0)
                .foregroundStyle(AmoledPalette.mutedText)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Bottom Milestone Bead Bar

    private var milestoneBeadBar: some View {
        let total = summary.milestones.count
        let beadSize: CGFloat = total > 14 ? 8 : (total > 10 ? 10 : 12)

        return HStack(spacing: 0) {
            ForEach(Array(summary.milestones.enumerated()), id: \.element.id) { idx, m in
                if idx > 0 {
                    // Connecting track segment between beads
                    Rectangle()
                        .fill(m.isCompleted || m.isCurrent ? accent.opacity(0.75) : AmoledPalette.subtleFill)
                        .frame(height: 2.5)
                        .frame(maxWidth: .infinity)
                }

                // Bead Node
                ZStack {
                    if m.isCompleted {
                        Circle()
                            .fill(accent)
                            .frame(width: beadSize, height: beadSize)
                    } else if m.isCurrent {
                        Circle()
                            .fill(accent.opacity(0.26))
                            .frame(width: beadSize + 8, height: beadSize + 8)
                        Circle()
                            .strokeBorder(accent, lineWidth: 2.5)
                            .background(Circle().fill(AmoledPalette.cardSurface))
                            .frame(width: beadSize + 2, height: beadSize + 2)
                            .shadow(color: accent.opacity(0.75), radius: 5)
                    } else {
                        Circle()
                            .fill(AmoledPalette.primaryText.opacity(0.18))
                            .frame(width: beadSize - 2, height: beadSize - 2)
                    }
                }
            }
        }
        .frame(height: 22)
        .padding(.horizontal, 4)
    }

    // MARK: - Celebration Banner

    private var celebrationBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: summary.newlyAchievedMilestone != nil ? "trophy.fill" : "sparkles")
                .font(.body)
                .foregroundStyle(AmoledPalette.warningAmber)

            VStack(alignment: .leading, spacing: 2) {
                if let achieved = summary.newlyAchievedMilestone {
                    Text("Milestone #\(achieved.index) Unlocked!")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AmoledPalette.primaryText)
                    Text("Your moving average crossed \(unit.format(achieved.targetWeightKg)).")
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.secondaryText)
                } else {
                    Text(summary.isLosingGoal ? "New All-Time Low!" : "New All-Time Best!")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AmoledPalette.primaryText)
                    Text("You just set a fresh personal record on your trend journey.")
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.secondaryText)
                }
            }

            Spacer()
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [accent.opacity(0.20), AmoledPalette.warningAmber.opacity(0.12)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(accent.opacity(0.38), lineWidth: 1)
                )
        )
    }
}

// MARK: - All Milestones Breakdown Modal Sheet

private struct AllMilestonesSheet: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let summary: TrendSummary
    let unit: WeightUnit
    let accent: Color

    var body: some View {
        NavigationStack {
            ZStack {
                AmoledPalette.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(summary.milestones) { m in
                            milestoneRow(m)
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.bold)
                        .foregroundStyle(accent)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func milestoneRow(_ m: WeightMilestone) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: m.isCompleted ? "checkmark.circle.fill" : (m.isCurrent ? "target" : "circle"))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(m.isCompleted ? AmoledPalette.positiveGreen : (m.isCurrent ? accent : AmoledPalette.mutedText))

                    Text("Milestone \(m.index)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(m.isCurrent ? AmoledPalette.primaryText : AmoledPalette.secondaryText)

                    if m.isCurrent {
                        Text("ACTIVE")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(accent, in: Capsule())
                    }
                }

                Spacer()

                Text(unit.format(m.targetWeightKg, includeUnit: true, decimals: 1))
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(m.isCompleted ? AmoledPalette.positiveGreen : AmoledPalette.primaryText)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(AmoledPalette.subtleFill)
                    Capsule()
                        .fill(m.isCompleted ? AmoledPalette.positiveGreen : accent)
                        .frame(width: max(0, geo.size.width * CGFloat(m.progress)))
                }
            }
            .frame(height: 6)

            HStack {
                Text("\(Int((m.progress * 100).rounded()))%")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(AmoledPalette.mutedText)
                Spacer()
                if let doneDate = m.completedDate {
                    Text("Reached \(doneDate.formatted(.dateTime.month(.abbreviated).day()))")
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.positiveGreen.opacity(0.9))
                } else if m.isCurrent, let currentKg = summary.latestRawWeightKg ?? summary.currentTrendWeightKg {
                    let rem = abs(currentKg - m.targetWeightKg)
                    Text("\(unit.format(rem, includeUnit: true, decimals: 1)) to go")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(accent)
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(AmoledPalette.cardSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(m.isCurrent ? accent.opacity(0.45) : AmoledPalette.hairline, lineWidth: 1)
                )
        )
    }
}
