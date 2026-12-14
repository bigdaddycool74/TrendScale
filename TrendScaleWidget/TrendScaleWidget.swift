import WidgetKit
import SwiftUI

// MARK: - Timeline Entry & Provider

struct TrendScaleWidgetEntry: TimelineEntry {
    let date: Date
    /// Live snapshot from the shared App Group; nil until the app has published data.
    let snapshot: WidgetSnapshot?
    /// Why `snapshot` is nil (signing/App Group issue vs. empty data).
    var diagnostic: String? = nil
}

struct TrendScaleTimelineProvider: TimelineProvider {
    private static func makeEntry(date: Date) -> TrendScaleWidgetEntry {
        let result = WidgetDataBridge.loadResult()
        return TrendScaleWidgetEntry(date: date, snapshot: result.snapshot, diagnostic: result.diagnostic)
    }

    func placeholder(in context: Context) -> TrendScaleWidgetEntry {
        Self.makeEntry(date: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (TrendScaleWidgetEntry) -> Void) {
        completion(Self.makeEntry(date: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TrendScaleWidgetEntry>) -> Void) {
        let now = Date()
        let entry = Self.makeEntry(date: now)
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
        let timeline = Timeline(entries: [entry], policy: .after(nextRefresh))
        completion(timeline)
    }
}

// MARK: - Color Helper (Self-Contained for Widget Extension)

private enum WidgetStyle {
    static let amoledBlack = Color.black
    static let cardSurface = Color(red: 0.08, green: 0.09, blue: 0.11)
    static let secondaryText = Color(red: 0.61, green: 0.64, blue: 0.69)
    static let positiveGreen = Color(red: 0.13, green: 0.77, blue: 0.37)
    static let negativeRed = Color(red: 0.94, green: 0.27, blue: 0.27)

    static func accentColor(from hex: String) -> Color {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var rgb: UInt64 = 0
        guard cleaned.count == 6, Scanner(string: cleaned).scanHexInt64(&rgb) else {
            return Color(red: 0.23, green: 0.51, blue: 0.96) // Sapphire fallback
        }
        let r = Double((rgb >> 16) & 0xFF) / 255.0
        let g = Double((rgb >> 8) & 0xFF) / 255.0
        let b = Double(rgb & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}

// MARK: - Widget Entry View Router

struct TrendScaleWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TrendScaleWidgetEntry

    var body: some View {
        if let snapshot = entry.snapshot {
            liveBody(snapshot)
        } else {
            EmptyWidgetView(diagnostic: entry.diagnostic)
                .containerBackground(WidgetStyle.amoledBlack, for: .widget)
        }
    }

    @ViewBuilder
    private func liveBody(_ snapshot: WidgetSnapshot) -> some View {
        switch family {
        case .systemSmall:
            SmallHomeWidgetView(snapshot: snapshot)
                .containerBackground(WidgetStyle.amoledBlack, for: .widget)
        case .systemMedium:
            MediumHomeWidgetView(snapshot: snapshot)
                .containerBackground(WidgetStyle.amoledBlack, for: .widget)
        case .accessoryCircular:
            CircularLockWidgetView(snapshot: snapshot)
                .containerBackground(.clear, for: .widget)
        case .accessoryRectangular:
            RectangularLockWidgetView(snapshot: snapshot)
                .containerBackground(.clear, for: .widget)
        default:
            SmallHomeWidgetView(snapshot: snapshot)
                .containerBackground(WidgetStyle.amoledBlack, for: .widget)
        }
    }
}

// MARK: - Empty State

private struct EmptyWidgetView: View {
    let diagnostic: String?

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "scalemass")
                .font(.title3)
            Text("Open TrendScale")
                .font(.system(size: 12, weight: .semibold))
                .multilineTextAlignment(.center)
            Text(diagnostic ?? "to log a weigh-in")
                .font(.system(size: 10))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
                .foregroundStyle(WidgetStyle.secondaryText)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Home Screen Small (.systemSmall)

private struct SmallHomeWidgetView: View {
    let snapshot: WidgetSnapshot

    private var accent: Color { WidgetStyle.accentColor(from: snapshot.accentColorHex) }
    private var rateColor: Color {
        snapshot.isFavorableRate ? WidgetStyle.positiveGreen : WidgetStyle.negativeRed
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Circle()
                    .fill(accent)
                    .frame(width: 6, height: 6)
                Text("TREND")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(WidgetStyle.secondaryText)
                Spacer()
                Text(snapshot.unit)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(accent)
            }

            // Large smoothed trend weight
            Text(snapshot.formattedSmoothed)
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .minimumScaleFactor(0.75)
                .lineLimit(1)

            // Weekly rate badge
            Text(snapshot.formattedWeeklyRateShort)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(rateColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(rateColor.opacity(0.18), in: Capsule())

            Spacer(minLength: 2)

            // Compact milestone progress bar
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(snapshot.milestoneIndex.map { "M\($0)" } ?? "Goal")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(WidgetStyle.secondaryText)
                    Spacer()
                    Text("\(Int((snapshot.milestoneProgress * 100).rounded()))%")
                        .font(.system(size: 10, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(accent)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.12))
                        Capsule()
                            .fill(accent)
                            .frame(width: max(4, geo.size.width * CGFloat(snapshot.milestoneProgress)))
                    }
                }
                .frame(height: 5)
            }
        }
        .padding(2)
    }
}

// MARK: - Home Screen Medium (.systemMedium)

private struct MediumHomeWidgetView: View {
    let snapshot: WidgetSnapshot

    private var accent: Color { WidgetStyle.accentColor(from: snapshot.accentColorHex) }
    private var rateColor: Color {
        snapshot.isFavorableRate ? WidgetStyle.positiveGreen : WidgetStyle.negativeRed
    }

    var body: some View {
        HStack(spacing: 14) {
            // Left: Current Weight (Hero) + Moving Avg Trend + Weekly Rate + 10-Day Best
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(accent)
                        .frame(width: 6, height: 6)
                    Text("TRENDSCALE")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(WidgetStyle.secondaryText)
                }

                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(snapshot.formattedRaw)
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)
                    Text(snapshot.unit)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(accent)
                }

                HStack(spacing: 4) {
                    Text("Trend")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(WidgetStyle.secondaryText)
                    Text(snapshot.formattedSmoothedWithUnit)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.92))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.85)

                Text(snapshot.formattedWeeklyRate)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(rateColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(rateColor.opacity(0.18), in: Capsule())

                Spacer(minLength: 0)

                HStack(spacing: 4) {
                    Text("10d Best:")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(WidgetStyle.secondaryText)
                    Text(snapshot.formattedTenDayBest)
                        .font(.system(size: 11, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle()
                .fill(Color.white.opacity(0.09))
                .frame(width: 1)
                .padding(.vertical, 4)

            // Right: Milestone Progress Bar, Next Milestone Target, Goal ETA
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(snapshot.milestoneIndex.map { "Milestone \($0)" } ?? "Milestone")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                        Spacer()
                        Text("\(Int((snapshot.milestoneProgress * 100).rounded()))%")
                            .font(.system(size: 11, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(accent)
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.12))
                            Capsule()
                                .fill(accent)
                                .frame(width: max(5, geo.size.width * CGFloat(snapshot.milestoneProgress)))
                        }
                    }
                    .frame(height: 7)
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("NEXT TARGET")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(WidgetStyle.secondaryText)
                        Text(snapshot.formattedNextMilestone)
                            .font(.system(size: 13, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(accent)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text("FINAL GOAL")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(WidgetStyle.secondaryText)
                        Text(snapshot.formattedFinalGoal)
                            .font(.system(size: 13, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                }

                Spacer(minLength: 0)

                HStack(spacing: 4) {
                    Image(systemName: "calendar")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(accent)
                    Text("Goal ETA:")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(WidgetStyle.secondaryText)
                    Spacer()
                    if let eta = snapshot.projectedGoalDate {
                        Text(eta.formatted(.dateTime.month(.abbreviated).day().year()))
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    } else {
                        Text("On Hold")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(WidgetStyle.secondaryText)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(WidgetStyle.cardSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(2)
    }
}

// MARK: - Lock Screen Circular (.accessoryCircular)

private struct CircularLockWidgetView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.22), lineWidth: 5)

            Circle()
                .trim(from: 0, to: CGFloat(max(0.03, min(1.0, snapshot.milestoneProgress))))
                .stroke(style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))

            VStack(spacing: 0) {
                Text(snapshot.formattedSmoothed)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text(snapshot.unit)
                    .font(.system(size: 8, weight: .semibold))
                    .opacity(0.75)
            }
            .padding(6)
        }
        .widgetAccentable()
    }
}

// MARK: - Lock Screen Rectangular (.accessoryRectangular)

private struct RectangularLockWidgetView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: "chart.xyaxis.line")
                    .font(.system(size: 10, weight: .bold))
                Text(snapshot.formattedSmoothedWithUnit)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .widgetAccentable()

            Text("Rate: \(snapshot.formattedWeeklyRateShort)")
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)

            Text("Next: \(snapshot.formattedNextMilestone)")
                .font(.system(size: 10, weight: .medium))
                .opacity(0.8)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Widget & Bundle Declaration

struct TrendScaleWidget: Widget {
    let kind: String = "TrendScaleWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TrendScaleTimelineProvider()) { entry in
            TrendScaleWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("TrendScale")
        .description("Track your smoothed weight trend, weekly pace, and milestone progress at a glance.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryCircular,
            .accessoryRectangular
        ])
    }
}

@main
struct TrendScaleWidgetBundle: WidgetBundle {
    var body: some Widget {
        TrendScaleWidget()
    }
}

#if DEBUG
#Preview("Small", as: .systemSmall) {
    TrendScaleWidget()
} timeline: {
    TrendScaleWidgetEntry(date: .now, snapshot: .placeholder)
}

#Preview("Medium", as: .systemMedium) {
    TrendScaleWidget()
} timeline: {
    TrendScaleWidgetEntry(date: .now, snapshot: .placeholder)
}

#Preview("Circular", as: .accessoryCircular) {
    TrendScaleWidget()
} timeline: {
    TrendScaleWidgetEntry(date: .now, snapshot: .placeholder)
}

#Preview("Rectangular", as: .accessoryRectangular) {
    TrendScaleWidget()
} timeline: {
    TrendScaleWidgetEntry(date: .now, snapshot: .placeholder)
}
#endif
