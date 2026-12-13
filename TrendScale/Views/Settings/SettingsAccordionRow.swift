import SwiftUI

struct SettingsAccordionRow<Content: View>: View {
    let icon: String
    let iconColor: Color
    let title: String
    let subtitle: String
    let accent: Color
    let isExpanded: Bool
    let onToggle: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onToggle) {
                HStack(spacing: 12) {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(iconColor)
                        .frame(width: 34, height: 34)
                        .background(iconColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(AmoledPalette.primaryText)
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.secondaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(isExpanded ? accent : AmoledPalette.mutedText)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                Divider()
                    .overlay(AmoledPalette.hairline)
                    .padding(.horizontal, 14)

                VStack(alignment: .leading, spacing: 12) {
                    content()
                }
                .padding(14)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(AmoledPalette.cardSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(isExpanded ? accent.opacity(0.35) : AmoledPalette.hairline, lineWidth: 1)
                )
        )
    }
}

struct SettingsNumericFieldRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var text: String
    let unitLabel: String
    let placeholder: String
    let onCommit: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AmoledPalette.primaryText)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(AmoledPalette.mutedText)
                }
            }
            Spacer()
            TextField(placeholder, text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(AmoledPalette.primaryText)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(width: 82)
                .background(AmoledPalette.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .onSubmit { onCommit() }
                .onChange(of: text) { _, _ in onCommit() }

            Text(unitLabel)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AmoledPalette.secondaryText)
                .frame(width: 28, alignment: .leading)
        }
        .padding(11)
        .background(AmoledPalette.elevatedSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct SettingsProfileHeaderCard: View {
    let profile: UserProfile
    let entryCount: Int
    let profileCount: Int
    let accent: Color
    let onRenameTap: () -> Void
    let onManageProfilesTap: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onRenameTap) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(accent.opacity(0.18))
                            .frame(width: 44, height: 44)
                        Circle()
                            .strokeBorder(accent.opacity(0.65), lineWidth: 1.5)
                            .frame(width: 44, height: 44)
                        Text(profile.name.first.map { String($0).uppercased() } ?? "P")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(accent)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(profile.name)
                                .font(.headline.weight(.bold))
                                .foregroundStyle(AmoledPalette.primaryText)
                                .lineLimit(1)

                            Image(systemName: "pencil")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(accent)
                        }

                        Text("\(entryCount) \(entryCount == 1 ? "entry" : "entries") • Tap to rename")
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.secondaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer()

            Button(action: onManageProfilesTap) {
                HStack(spacing: 5) {
                    Image(systemName: "person.2.fill")
                        .font(.caption2)
                    Text(profileCount > 1 ? "Profiles (\(profileCount))" : "Profiles")
                        .font(.caption.weight(.bold))
                }
                .foregroundStyle(accent)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(accent.opacity(0.14), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(AmoledPalette.cardSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(accent.opacity(0.32), lineWidth: 1)
                )
        )
    }
}
