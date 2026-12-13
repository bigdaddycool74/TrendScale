import SwiftUI

struct ChartTimeframeBar: View {
    @Binding var timeframe: ChartTimeframe
    let accent: Color
    let onSelect: (ChartTimeframe) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(ChartTimeframe.allCases) { tf in
                let isSelected = timeframe == tf
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        timeframe = tf
                        onSelect(tf)
                    }
                } label: {
                    Text(tf.rawValue)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(isSelected ? .black : AmoledPalette.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .padding(.horizontal, tf == .monthly ? 9 : 6)
                        .padding(.vertical, 8)
                        .frame(maxWidth: tf == .monthly ? nil : .infinity)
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
