import SwiftUI

struct BMICard: View {
    let profile: UserProfile
    let summary: TrendSummary
    let unit: WeightUnit
    let accent: Color

    @State private var showThresholds: Bool = false

    private var bmiStandardBinding: Binding<BMIStandard> {
        Binding(
            get: { profile.bmiStandard },
            set: { profile.bmiStandard = $0 }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionCardHeader(
                    title: "BMI Spectrum",
                    icon: "figure.stand",
                    accent: accent
                )

                Picker("BMI Standard", selection: bmiStandardBinding) {
                    ForEach(BMIStandard.allCases) { std in
                        Text(std.displayName).tag(std)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 112)
            }

            if let bmi = summary.bmi, let currentKg = summary.currentTrendWeightKg {
                // Current BMI readout
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(String(format: "%.1f", bmi.currentBMI))
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(bmi.currentCategory.color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    Text(bmi.currentCategory.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AmoledPalette.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(bmi.currentCategory.color.opacity(0.20), in: Capsule())

                    Spacer(minLength: 4)

                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Healthy Range")
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.mutedText)
                            .lineLimit(1)
                        Text("\(unit.format(bmi.healthyMinKg, includeUnit: false))–\(unit.format(bmi.healthyMaxKg, includeUnit: true))")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(AmoledPalette.positiveGreen)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                }

                // Intermediate target callout when above the Normal/Healthy BMI upper threshold
                if currentKg > bmi.healthyMaxKg + 0.05 {
                    let kgToNormal = currentKg - bmi.healthyMaxKg
                    HStack(spacing: 7) {
                        Image(systemName: "target")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(AmoledPalette.positiveGreen)
                        Text("\(unit.format(kgToNormal, includeUnit: true, decimals: 1)) to Normal BMI")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(AmoledPalette.primaryText)
                        Spacer()
                        Text("BMI < 25.0")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(AmoledPalette.positiveGreen)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(AmoledPalette.positiveGreen.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                // Visual spectrum bar spanning from user's highest recorded weight down to their healthy range
                spectrumBar(bmi: bmi, currentKg: currentKg, goalKg: profile.goalWeightKg)

                // Exact weight thresholds toggleable list
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showThresholds.toggle()
                    }
                } label: {
                    HStack {
                        Text(showThresholds ? "Hide \(profile.bmiStandard.displayName) Weight Thresholds" : "View \(profile.bmiStandard.displayName) Weight Thresholds")
                            .font(.caption.weight(.semibold))
                        Spacer()
                        Image(systemName: showThresholds ? "chevron.up" : "chevron.down")
                            .font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(accent)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                if showThresholds {
                    VStack(spacing: 6) {
                        ForEach(bmi.categories) { cat in
                            let isCurrent = cat.id == bmi.currentCategory.id
                            HStack {
                                Circle()
                                    .fill(cat.color)
                                    .frame(width: 8, height: 8)

                                Text(cat.name)
                                    .font(.caption.weight(isCurrent ? .bold : .medium))
                                    .foregroundStyle(isCurrent ? AmoledPalette.primaryText : AmoledPalette.secondaryText)

                                Spacer()

                                Text(thresholdRangeText(cat))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(isCurrent ? cat.color : AmoledPalette.secondaryText)
                            }
                            .padding(.vertical, 6)
                            .padding(.horizontal, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(isCurrent ? cat.color.opacity(0.14) : Color.clear)
                            )
                        }
                    }
                    .padding(8)
                    .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            } else {
                Text("Log your first weigh-in and set your height in Settings to compute your personalized BMI spectrum.")
                    .font(.caption)
                    .foregroundStyle(AmoledPalette.secondaryText)
            }
        }
        .amoledCard()
    }

    private func spectrumBar(bmi: BMISummary, currentKg: Double, goalKg: Double) -> some View {
        // Span from user's healthy lower bound up to max(highestRecordedKg, healthyMaxKg + 5)
        let minSpanKg = min(bmi.healthyMinKg, currentKg, goalKg)
        let maxSpanKg = max(bmi.highestRecordedKg, bmi.healthyMaxKg * 1.15, currentKg)
        let totalSpan = max(1.0, maxSpanKg - minSpanKg)

        // Position helper: high weight on left -> healthy range on right (journey direction)
        // or healthy on left -> high on right. Showing Healthy (left) -> Highest Recorded (right)
        // matches standard BMI scales while explicitly labeling both anchors.
        func normalizedX(_ weightKg: Double) -> CGFloat {
            let clamped = max(minSpanKg, min(maxSpanKg, weightKg))
            return CGFloat((clamped - minSpanKg) / totalSpan)
        }

        return VStack(spacing: 8) {
            GeometryReader { geo in
                let width = geo.size.width

                ZStack(alignment: .leading) {
                    // Segmented color bands clipped to rounded capsule
                    HStack(spacing: 1) {
                        ForEach(bmi.categories) { cat in
                            let segLow = max(minSpanKg, cat.minWeightKg)
                            let segHigh = min(maxSpanKg, cat.maxWeightKg ?? maxSpanKg)
                            if segHigh > segLow {
                                let frac = CGFloat((segHigh - segLow) / totalSpan)
                                Rectangle()
                                    .fill(cat.color.opacity(0.85))
                                    .frame(width: max(2, width * frac))
                            }
                        }
                    }
                    .frame(height: 12)
                    .clipShape(Capsule())

                    // Goal marker (subtle hollow ring)
                    let goalX = normalizedX(goalKg) * width
                    Circle()
                        .strokeBorder(AmoledPalette.primaryText, lineWidth: 2)
                        .background(Circle().fill(AmoledPalette.background))
                        .frame(width: 12, height: 12)
                        .offset(x: max(0, min(width - 12, goalX - 6)))

                    // Current trend marker (prominent glowing indicator)
                    let currX = normalizedX(currentKg) * width
                    Circle()
                        .fill(.white)
                        .overlay(Circle().strokeBorder(bmi.currentCategory.color, lineWidth: 3))
                        .frame(width: 18, height: 18)
                        .shadow(color: bmi.currentCategory.color.opacity(0.7), radius: 4)
                        .offset(x: max(0, min(width - 18, currX - 9)))
                }
            }
            .frame(height: 20)

            HStack {
                Text("Healthy \(unit.format(bmi.healthyMinKg, includeUnit: true, decimals: 0))")
                    .font(.caption2)
                    .foregroundStyle(AmoledPalette.positiveGreen)
                Spacer()
                Text("Goal \(unit.format(goalKg, includeUnit: true, decimals: 1))")
                    .font(.caption2)
                    .foregroundStyle(AmoledPalette.secondaryText)
                Spacer()
                Text("Peak \(unit.format(bmi.highestRecordedKg, includeUnit: true, decimals: 1))")
                    .font(.caption2)
                    .foregroundStyle(AmoledPalette.mutedText)
            }
        }
    }

    private func thresholdRangeText(_ cat: BMICategoryInfo) -> String {
        if cat.minWeightKg <= 0.1, let maxW = cat.maxWeightKg {
            return "< \(unit.format(maxW, includeUnit: true, decimals: 1))"
        } else if let maxW = cat.maxWeightKg {
            return "\(unit.format(cat.minWeightKg, includeUnit: false, decimals: 1)) – \(unit.format(maxW, includeUnit: true, decimals: 1))"
        } else {
            return "≥ \(unit.format(cat.minWeightKg, includeUnit: true, decimals: 1))"
        }
    }
}
