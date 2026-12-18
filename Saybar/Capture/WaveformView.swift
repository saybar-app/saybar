import SwiftUI

/// Seven rounded accent bars with a marigold glow that follow the voice level, newest on the right.
struct WaveformView: View {
    let levels: [Float]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .center, spacing: Tokens.Metrics.waveformBarSpacing) {
            ForEach(levels.indices, id: \.self) { index in
                Capsule()
                    .fill(Tokens.Palette.accent)
                    .frame(width: Tokens.Metrics.waveformBarWidth, height: height(for: levels[index]))
            }
        }
        .frame(height: Tokens.Metrics.waveformMaxHeight)
        .shadow(color: Tokens.Palette.accent.opacity(Tokens.Palette.accentGlowOpacity), radius: Tokens.Metrics.accentGlowRadius)
        .animation(reduceMotion ? nil : .easeOut(duration: Tokens.Timing.waveformStep), value: levels)
        .accessibilityHidden(true)
    }

    private func height(for level: Float) -> CGFloat {
        let minimum = Tokens.Metrics.waveformMinHeight
        return minimum + CGFloat(level) * (Tokens.Metrics.waveformMaxHeight - minimum)
    }
}
