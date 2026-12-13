import SwiftUI

struct ChartTimeframeBar: View {
    @Binding var timeframe: ChartTimeframe
    let accent: Color
    let onSelect: (ChartTimeframe) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(ChartTimeframe.allCases) { tf in
                let isSelected = timeframe == tf
                let isMonthly = tf == .monthly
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
                        .fixedSize(horizontal: isMonthly, vertical: false)
                        .padding(.horizontal, isMonthly ? 10 : 4)
                        .padding(.vertical, 8)
                        .frame(maxWidth: isMonthly ? nil : .infinity)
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
                .layoutPriority(isMonthly ? 1 : 0)
            }
        }
        .padding(.vertical, 1)
    }
}
