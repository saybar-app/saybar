import SwiftUI

/// A soft moving highlight on a capsule, shown while a note is being sorted.
struct ShimmerCapsule: View {
    var width: CGFloat = Tokens.Metrics.chipShimmerWidth
    var height: CGFloat = Tokens.Metrics.chipHeight

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -1

    var body: some View {
        Capsule()
            .fill(Tokens.Palette.hairline)
            .overlay {
                if !reduceMotion {
                    LinearGradient(
                        colors: [.clear, Tokens.Palette.shimmerHighlight, .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: width * Tokens.Motion.shimmerBandFraction)
                    .offset(x: phase * width)
                }
            }
            .clipShape(Capsule())
            .frame(width: width, height: height)
            .opacity(reduceMotion ? Tokens.Motion.shimmerStillOpacity : 1)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: Tokens.Motion.shimmerPeriod).repeatForever(autoreverses: false)) {
                    phase = 1
                }
            }
            .accessibilityLabel(Strings.Toast.sorting)
    }
}
