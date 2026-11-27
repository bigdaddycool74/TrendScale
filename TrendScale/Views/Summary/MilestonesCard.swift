import SwiftUI

struct MilestonesCard: View {
    let summary: TrendSummary
    let unit: WeightUnit
    let accent: Color

    @State private var showAllMilestones: Bool = false

    private var completedCount: Int {
        summary.milestones.filter(\.isCompleted).count
    }

    private var displayedMilestones: [WeightMilestone] {
        if showAllMilestones || summary.milestones.count <= 4 {
            return summary.milestones
        }
        // Show one completed (if any), current, and next two upcoming
        if let currentIdx = summary.milestones.firstIndex(where: \.isCurrent) {
            let start = max(0, currentIdx - 1)
            let end = min(summary.milestones.count, start + 4)
            return Array(summary.milestones[start..<end])
        }
        return Array(summary.milestones.prefix(4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionCardHeader(
                title: "Milestones",
                icon: "flag.checkered.2.crossed",
                accent: accent,
                trailingBadge: summary.milestones.isEmpty ? nil : "\(completedCount)/\(summary.milestones.count) Done"
            )

            // New-Low / New-Milestone Celebration Banner
            if summary.isNewLowRecord || summary.newlyAchievedMilestone != nil {
                celebrationBanner
            }

            if summary.milestones.isEmpty {
                Text("Set a Goal Weight different from your Starting Weight in Settings to unlock incremental mini-goals.")
                    .font(.caption)
                    .foregroundStyle(AmoledPalette.secondaryText)
            } else {
                VStack(spacing: 10) {
                    ForEach(displayedMilestones) { milestone in
                        milestoneRow(milestone)
                    }
                }

                if summary.milestones.count > 4 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            showAllMilestones.toggle()
                        }
                    } label: {
                        HStack {
                            Text(showAllMilestones ? "Show Focused View" : "Show All \(summary.milestones.count) Milestones")
                                .font(.caption.weight(.semibold))
                            Image(systemName: showAllMilestones ? "chevron.up" : "chevron.down")
                                .font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
        }
        .amoledCard()
    }

    private var celebrationBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: summary.newlyAchievedMilestone != nil ? "trophy.fill" : "sparkles")
                .font(.title3)
                .foregroundStyle(AmoledPalette.warningAmber)

            VStack(alignment: .leading, spacing: 2) {
                if let achieved = summary.newlyAchievedMilestone {
                    Text("Milestone #\(achieved.index) Unlocked!")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                    Text("Your moving average crossed \(unit.format(achieved.targetWeightKg)). Keep the momentum!")
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.secondaryText)
                } else {
                    Text(summary.isLosingGoal ? "New All-Time Low!" : "New All-Time Best!")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                    Text("You just set a fresh personal record on your trend journey.")
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.secondaryText)
                }
            }

            Spacer()
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [accent.opacity(0.22), AmoledPalette.warningAmber.opacity(0.12)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(accent.opacity(0.4), lineWidth: 1)
                )
        )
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
                        .foregroundStyle(m.isCurrent ? .white : AmoledPalette.secondaryText)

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
                    .foregroundStyle(m.isCompleted ? AmoledPalette.positiveGreen : .white)
            }

            // Custom slim progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.08))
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
                } else if m.isCurrent, let trendKg = summary.currentTrendWeightKg {
                    let rem = abs(trendKg - m.targetWeightKg)
                    Text("\(unit.format(rem, includeUnit: true, decimals: 1)) to go")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(accent)
                }
            }
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(AmoledPalette.elevatedSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(m.isCurrent ? accent.opacity(0.45) : Color.clear, lineWidth: 1)
                )
        )
    }
}
