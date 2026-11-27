import SwiftUI

/// Compact 3x3 donut swatch grid sheet for selecting among the 9 AMOLED accent color themes.
struct ThemePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selectedTheme: AccentTheme

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                AmoledPalette.background.ignoresSafeArea()

                VStack(spacing: 20) {
                    VStack(spacing: 4) {
                        Text("AMOLED True Black (#000000)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AmoledPalette.secondaryText)
                        Text("Choose an accent color for charts, trends, and controls.")
                            .font(.caption2)
                            .foregroundStyle(AmoledPalette.mutedText)
                    }
                    .padding(.top, 4)

                    LazyVGrid(columns: columns, spacing: 18) {
                        ForEach(AccentTheme.allCases) { theme in
                            donutSwatch(for: theme)
                        }
                    }
                    .padding(18)
                    .background(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(AmoledPalette.cardSurface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .strokeBorder(AmoledPalette.hairline, lineWidth: 1)
                            )
                    )
                    .padding(.horizontal, 18)

                    Spacer()
                }
                .padding(.top, 8)
            }
            .navigationTitle("Accent Theme")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.bold)
                        .foregroundStyle(selectedTheme.primaryColor)
                }
            }
        }
        .presentationDetents([.height(430), .medium])
        .presentationDragIndicator(.visible)
        .preferredColorScheme(.dark)
    }

    private func donutSwatch(for theme: AccentTheme) -> some View {
        let isSelected = selectedTheme == theme

        return Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) {
                selectedTheme = theme
            }
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    // Outer selection halo
                    Circle()
                        .strokeBorder(isSelected ? Color.white : Color.clear, lineWidth: 2.5)
                        .frame(width: 62, height: 62)

                    // Donut ring
                    Circle()
                        .strokeBorder(
                            AngularGradient(
                                colors: [theme.primaryColor, theme.secondaryColor, theme.primaryColor],
                                center: .center
                            ),
                            lineWidth: 11
                        )
                        .frame(width: 50, height: 50)

                    // AMOLED True Black inner hole with checkmark when active
                    Circle()
                        .fill(AmoledPalette.background)
                        .frame(width: 28, height: 28)

                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(theme.primaryColor)
                    }
                }

                Text(theme.displayName)
                    .font(.caption.weight(isSelected ? .bold : .medium))
                    .foregroundStyle(isSelected ? .white : AmoledPalette.secondaryText)
            }
        }
        .buttonStyle(.plain)
    }
}

#if DEBUG
#Preview {
    ThemePickerSheet(selectedTheme: .constant(.sapphire))
}
#endif
