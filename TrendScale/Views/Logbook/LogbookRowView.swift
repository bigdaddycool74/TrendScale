import SwiftUI

struct LogbookMonthGroup: Identifiable {
    let id: String
    let title: String
    let entries: [WeightEntry]
    let monthChangeKg: Double?
}

struct LogbookHeaderRow: View {
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("DATE")
                    .lineLimit(1)
                    .frame(width: 56, alignment: .leading)

                Text("WEIGHT")
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .trailing)

                Text("CHANGE")
                    .lineLimit(1)
                    .frame(width: 72, alignment: .trailing)

                Text("TREND")
                    .lineLimit(1)
                    .frame(width: 72, alignment: .trailing)

                Text("NOTE")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(width: 40, alignment: .center)
            }
            .font(.system(size: 10, weight: .bold))
            .tracking(0.6)
            .foregroundStyle(AmoledPalette.mutedText)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(AmoledPalette.background)

            Divider().overlay(AmoledPalette.hairline)
        }
    }
}

struct LogbookMonthHeader: View {
    let group: LogbookMonthGroup
    let isCollapsed: Bool
    let isLosingGoal: Bool
    let unit: WeightUnit
    let accent: Color
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 6) {
                Text(group.title.uppercased())
                    .font(.caption.weight(.bold))
                    .tracking(0.6)
                    .foregroundStyle(AmoledPalette.primaryText)

                Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(accent)

                Spacer()

                if let change = group.monthChangeKg {
                    let favorable = isLosingGoal ? change <= 0 : change >= 0
                    Text(unit.formatDelta(change, includeUnit: true, decimals: 1))
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(favorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed)
                    Text("•")
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.mutedText)
                }

                Text("\(group.entries.count) \(group.entries.count == 1 ? "log" : "logs")")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AmoledPalette.secondaryText)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(AmoledPalette.elevatedSurface)
            .overlay(alignment: .bottom) {
                Divider().overlay(AmoledPalette.hairline)
            }
        }
        .buttonStyle(.plain)
    }
}

struct LogbookRowView: View {
    let entry: WeightEntry
    let trendKg: Double
    let isLosingGoal: Bool
    let unit: WeightUnit
    let accent: Color
    let onTap: () -> Void
    let onDelete: () -> Void

    private var hasUserNote: Bool {
        let trimmed = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && !trimmed.hasPrefix("Synced via ")
    }

    var body: some View {
        let deltaKg = entry.weightKg - trendKg
        let isFavorable = isLosingGoal ? deltaKg <= 0 : deltaKg >= 0

        Button(action: onTap) {
            HStack(spacing: 6) {
                // 1. DATE: compact "27 Fri"
                HStack(spacing: 4) {
                    Text(entry.date.formatted(.dateTime.day(.twoDigits)))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(AmoledPalette.primaryText)
                    Text(entry.date.formatted(.dateTime.weekday(.abbreviated)))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AmoledPalette.mutedText)
                }
                .frame(width: 56, alignment: .leading)

                // 2. WEIGHT: tabular digits
                Text(unit.format(entry.weightKg, includeUnit: true, decimals: 1))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(AmoledPalette.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity, alignment: .trailing)

                // 3. CHANGE: green/red delta pill
                HStack {
                    Spacer(minLength: 0)
                    Text(unit.formatDelta(deltaKg, includeUnit: true, decimals: 1))
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(isFavorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            (isFavorable ? AmoledPalette.positiveGreen : AmoledPalette.negativeRed).opacity(0.15),
                            in: Capsule()
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(width: 72, alignment: .trailing)

                // 4. TREND: soft accent smoothed weight
                Text(unit.format(trendKg, includeUnit: true, decimals: 1))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(accent.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(width: 72, alignment: .trailing)

                // 5. NOTE: amber note icon ONLY when non-empty
                Group {
                    if hasUserNote {
                        Image(systemName: "doc.text.fill")
                            .font(.caption)
                            .foregroundStyle(AmoledPalette.warningAmber)
                    } else {
                        Color.clear
                            .frame(width: 12, height: 12)
                    }
                }
                .frame(width: 40, alignment: .center)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(AmoledPalette.background)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(action: onTap) {
                Label("Edit Weight & Note", systemImage: "pencil")
            }

            Button(role: .destructive, action: onDelete) {
                Label("Delete Entry", systemImage: "trash")
            }
        }
    }
}

struct LogbookEmptyStateView: View {
    let accent: Color
    let onLogWeightTap: () -> Void
    let onImportTap: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "list.bullet.rectangle.portrait")
                .font(.system(size: 40))
                .foregroundStyle(accent)

            Text("Your Logbook is Empty")
                .font(.headline.weight(.bold))
                .foregroundStyle(AmoledPalette.primaryText)

            Text("Tap + to record a weigh-in or import existing history from Fasty or Happy Scale CSV files.")
                .font(.caption)
                .foregroundStyle(AmoledPalette.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)

            HStack(spacing: 12) {
                Button(action: onLogWeightTap) {
                    Text("+ Log Weight")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(accent, in: Capsule())
                }

                Button(action: onImportTap) {
                    Label("Import CSV", systemImage: "square.and.arrow.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(accent.opacity(0.15), in: Capsule())
                }
            }
        }
    }
}
