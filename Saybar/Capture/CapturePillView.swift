import SwiftUI

/// The voice capture pill: waveform on the left, words as they arrive in the
/// middle with older words fading out to the left, and a hint on the right.
struct CapturePillView: View {
    let model: CapturePillModel
    let speechModel: SpeechModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let centre = model.centre {
            pill
                .position(centre)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            pill
                .padding(Tokens.Metrics.shadowMargin)
        }
    }

    /// Hidden, the pill sits squeezed onto the menu-bar icon (or just above its place, if there's
    /// no icon); shown, it springs out to full size. Under Reduce Motion it only fades.
    private var pill: some View {
        let hidden = !model.isVisible && !reduceMotion
        let offset = model.source.map { CGSize(width: $0.x - (model.centre?.x ?? 0), height: $0.y - (model.centre?.y ?? 0)) }
            ?? CGSize(width: 0, height: -Tokens.Motion.riseDistance)
        let scale = model.source == nil ? CGSize(width: Tokens.Motion.captureEnterScale, height: Tokens.Motion.captureEnterScale) : model.sourceScale
        return content
            .scaleEffect(hidden ? scale : CGSize(width: 1, height: 1))
            .offset(hidden ? offset : .zero)
            .opacity(model.isVisible ? 1 : 0)
            .animation(model.isVisible ? (reduceMotion ? Tokens.Motion.fade : Tokens.Motion.pillLaunch) : (reduceMotion ? Tokens.Motion.fade : Tokens.Motion.pillCollapse), value: model.isVisible)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(accessibilityText)
    }

    private var content: some View {
        HStack(spacing: Tokens.Metrics.unit * 3) {
            switch model.mode {
            case .listening(let holdToTalk):
                WaveformView(levels: model.levels)
                    .fixedSize()
                words
                hint(model.elapsedSeconds.map(Strings.Voice.elapsed) ?? (holdToTalk ? Strings.Voice.releaseToSave : Strings.Voice.pauseToSave))
            case .preparing:
                ProgressView(value: downloadFraction)
                    .progressViewStyle(.circular)
                    .controlSize(.small)
                    .tint(Tokens.Palette.accent)
                Text(preparingText)
                    .font(Tokens.Typography.control)
                    .foregroundStyle(Tokens.Palette.ink)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, Tokens.Metrics.captureHorizontalPadding)
        .frame(width: Tokens.Metrics.voicePillWidth, height: Tokens.Metrics.capturePillHeight)
        .floatingSurface(Capsule())
    }

    // MARK: Parts

    /// Short text sits on the left. Once it overflows, the newest words stay on the right and
    /// the oldest slide out under a fade. Either way the words only take the space between the
    /// waveform and the hint, so neither moves.
    private var words: some View {
        ViewThatFits(in: .horizontal) {
            wordsText
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            wordsText
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .trailing)
                .clipped()
                .mask {
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .black, location: Tokens.Metrics.wordsFadeFraction),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                }
        }
    }

    private var wordsText: some View {
        Group {
            if model.transcript.isEmpty {
                Text(Strings.Voice.listening)
                    .foregroundStyle(Tokens.Palette.inkQuiet)
            } else {
                Text(styledTranscript)
            }
        }
        .font(Tokens.Typography.note)
        .lineLimit(1)
        .fixedSize()
    }

    /// Settled words in ink; the recogniser's current guess in quiet ink.
    private var styledTranscript: AttributedString {
        let settledText = model.transcript.finalized.trimmingCharacters(in: .whitespaces)
        let guessText = model.transcript.volatile.trimmingCharacters(in: .whitespaces)
        let joined = TranscriptAssembler.join(settledText, guessText)
        var settled = AttributedString(settledText)
        settled.foregroundColor = Tokens.Palette.ink
        var guess = AttributedString(String(joined.dropFirst(settledText.count)))
        guess.foregroundColor = Tokens.Palette.inkQuiet
        return settled + guess
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(Tokens.Typography.caption)
            .foregroundStyle(Tokens.Palette.inkQuiet)
            .fixedSize()
            .layoutPriority(1)
    }

    private var downloadFraction: Double {
        if case .downloading(let fraction) = speechModel.state { return fraction }
        return 0
    }

    private var preparingText: String {
        if case .downloading(let fraction) = speechModel.state, fraction > 0 {
            return Strings.Voice.gettingReadyProgress(Int((fraction * 100).rounded()))
        }
        return Strings.Voice.gettingReady
    }

    private var accessibilityText: String {
        switch model.mode {
        case .listening: model.transcript.isEmpty ? Strings.Voice.listening : model.transcript.display
        case .preparing: preparingText
        }
    }
}
