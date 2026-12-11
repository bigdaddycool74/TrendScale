import SwiftUI

struct ChartTimeframeBar: View {
    @Binding var timeframe: ChartTimeframe
    let accent: Color
    let onSelect: (ChartTimeframe) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(ChartTimeframe.allCases) { tf in
                    let isSelected = timeframe == tf
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            timeframe = tf
                            onSelect(tf)
                        }
                    } label: {
                        Text(tf.rawValue)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(isSelected ? .black : AmoledPalette.secondaryText)
                            .padding(.horizontal, tf == .monthly ? 13 : 11)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(isSelected ? accent : AmoledPalette.cardSurface)
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(isSelected ? Color.clear : AmoledPalette.hairline, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 1)
        }
    }
}
