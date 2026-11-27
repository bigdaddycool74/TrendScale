import SwiftUI

struct AmoledCardModifier: ViewModifier {
    var padding: CGFloat = 16
    var cornerRadius: CGFloat = 20

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(AmoledPalette.cardSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(AmoledPalette.hairline, lineWidth: 1)
                    )
            )
    }
}

extension View {
    func amoledCard(padding: CGFloat = 16, cornerRadius: CGFloat = 20) -> some View {
        modifier(AmoledCardModifier(padding: padding, cornerRadius: cornerRadius))
    }
}

struct SectionCardHeader: View {
    let title: String
    let icon: String
    let accent: Color
    var trailingBadge: String? = nil

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 24, height: 24)
                .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AmoledPalette.primaryText)

            Spacer()

            if let badge = trailingBadge {
                Text(badge)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(accent.opacity(0.14), in: Capsule())
            }
        }
    }
}
