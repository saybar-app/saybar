import SwiftUI

/// The looping demo on the first welcome step: words arrive in a small capture pill, then the
/// note rises as a toast filed under a category. Drawn, not a video. Under Reduce Motion it
/// shows the finished toast and stays still.
struct WelcomeDemo: View {
    @State private var wordCount = 0
    @State private var showsToast = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let words = Strings.Welcome.demoWords.split(separator: " ").map(String.init)

    var body: some View {
        VStack(spacing: Tokens.Metrics.unit * 3) {
            pill
                .opacity(showsToast ? 0 : 1)
                .scaleEffect(showsToast ? Tokens.Motion.captureEnterScale : 1)
            toast
                .opacity(showsToast ? 1 : 0)
                .offset(y: showsToast ? 0 : Tokens.Motion.riseDistance)
        }
        .animation(Tokens.Motion.enter, value: showsToast)
        .animation(Tokens.Motion.fade, value: wordCount)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Strings.Welcome.introBody)
        .task { await loop() }
    }

    private var pill: some View {
        HStack(spacing: Tokens.Metrics.unit * 3) {
            WaveformView(levels: (0..<Tokens.Metrics.waveformBarCount).map { index in
                wordCount < words.count ? Float((index * 37 + wordCount * 53) % 100) / 100 : 0
            })
            .fixedSize()
            Text(words.prefix(wordCount).joined(separator: " "))
                .font(Tokens.Typography.control)
                .foregroundStyle(Tokens.Palette.ink)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Tokens.Metrics.captureHorizontalPadding)
        .frame(width: Tokens.Metrics.demoPillWidth, height: Tokens.Metrics.capturePillHeight)
        .background(Capsule().fill(Tokens.Palette.cardFill.opacity(Tokens.Palette.cardHoverOpacity)))
    }

    private var toast: some View {
        VStack(alignment: .leading, spacing: Tokens.Metrics.unit * 2) {
            CategoryTag(name: Strings.Welcome.demoCategory, colorIndex: 0)
            Text(Strings.Welcome.demoWords)
                .font(Tokens.Typography.control)
                .foregroundStyle(Tokens.Palette.ink)
        }
        .padding(Tokens.Metrics.cardPadding)
        .frame(width: Tokens.Metrics.demoToastWidth, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Tokens.Metrics.cardRadius, style: .continuous).fill(Tokens.Palette.cardFill.opacity(Tokens.Palette.cardHoverOpacity)))
    }

    private func loop() async {
        guard !reduceMotion else {
            wordCount = words.count
            showsToast = true
            return
        }
        while !Task.isCancelled {
            showsToast = false
            wordCount = 0
            for count in 1...words.count {
                try? await Task.sleep(for: .seconds(Tokens.Motion.demoWordStep))
                wordCount = count
            }
            try? await Task.sleep(for: .seconds(Tokens.Motion.demoWordStep * 2))
            showsToast = true
            try? await Task.sleep(for: .seconds(Tokens.Motion.demoToastHold))
        }
    }
}
