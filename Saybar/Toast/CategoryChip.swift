import SwiftUI

/// Colour dot plus category name, or a shimmer while sorting runs.
struct CategoryChip: View {
    let state: ChipState

    var body: some View {
        ZStack(alignment: .leading) {
            if state == .sorting {
                ShimmerCapsule()
                    .transition(.opacity)
            } else {
                label
                    .transition(.opacity)
            }
        }
        .animation(Tokens.Motion.fade, value: state)
    }

    private var label: some View {
        HStack(spacing: Tokens.Metrics.unit * 1.5) {
            Circle()
                .fill(dotColor)
                .frame(width: Tokens.Metrics.chipDot, height: Tokens.Metrics.chipDot)
            Text(state.name)
                .font(Tokens.Typography.name)
                .foregroundStyle(Tokens.Palette.ink)
                .lineLimit(1)
        }
        .padding(.horizontal, Tokens.Metrics.chipHorizontalPadding)
        .frame(height: Tokens.Metrics.chipHeight)
        .background(Capsule().fill(Tokens.Palette.hairline))
        .contentShape(Capsule())
    }

    private var dotColor: Color {
        if case .filed(let category) = state {
            return Tokens.Palette.category(category.colorIndex)
        }
        return Tokens.Palette.inkQuiet
    }
}
