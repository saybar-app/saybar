import SwiftUI

/// The 4-point accent bar along the toast's bottom edge, with a soft glow. It drains from left to right over the
/// toast's lifetime and holds still while the timer is paused.
struct ToastProgressBar: View {
    let timer: ToastTimer

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: timer.isPaused)) { context in
            let fraction = timer.fractionRemaining(at: context.date)
            GeometryReader { proxy in
                Rectangle()
                    .fill(Tokens.Palette.accent)
                    .frame(width: proxy.size.width * fraction)
                    .shadow(color: Tokens.Palette.accent.opacity(Tokens.Palette.accentGlowOpacity), radius: Tokens.Metrics.accentGlowRadius)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .frame(height: Tokens.Metrics.progressBarHeight)
        .accessibilityHidden(true)
    }
}
