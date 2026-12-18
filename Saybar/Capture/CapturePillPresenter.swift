import AppKit

/// Shows the voice capture pill centred just under the menu bar of the active screen, growing
/// out of the menu-bar icon and collapsing back into it. The pill never takes
/// keyboard focus or clicks, so the user's own app stays in charge.
final class CapturePillPresenter {
    let model = CapturePillModel()
    private let panel = FloatingPanel(allowsKey: false)
    private var hideTask: Task<Void, Never>?
    /// The menu-bar icon's frame on screen, if it's showing.
    var iconFrame: (() -> NSRect?)?

    init(speechModel: SpeechModel) {
        let hosting = FirstClickHostingView(rootView: CapturePillView(model: model, speechModel: speechModel))
        hosting.sizingOptions = []
        panel.contentView = hosting
        panel.ignoresMouseEvents = true
        // Above the menu bar, so the pill visibly shrinks onto the icon rather than under the bar.
        panel.level = .statusBar
    }

    func show(_ mode: CapturePillModel.Mode) {
        hideTask?.cancel()
        let wasVisible = panel.isVisible && model.isVisible
        model.reset(mode)
        guard !wasVisible else { return }
        guard let screen = ScreenLocator.activeScreen() else { return }

        let margin = Tokens.Metrics.shadowMargin
        let pillSize = NSSize(width: Tokens.Metrics.voicePillWidth, height: Tokens.Metrics.capturePillHeight)
        let visible = screen.visibleFrame
        let pill = NSRect(
            x: (visible.midX - pillSize.width / 2).rounded(),
            y: visible.maxY - Tokens.Metrics.voicePillTopInset - pillSize.height,
            width: pillSize.width,
            height: pillSize.height
        )
        let icon = iconFrame?().flatMap { $0.width > 0 && screen.frame.intersects($0) ? $0 : nil }
        let frame = (icon.map { pill.union($0) } ?? pill).insetBy(dx: -margin, dy: -margin)
        panel.setFrame(frame, display: true)
        model.centre = CGPoint(x: pill.midX - frame.minX, y: frame.maxY - pill.midY)
        model.source = icon.map { CGPoint(x: $0.midX - frame.minX, y: frame.maxY - $0.midY) }
        model.sourceScale = icon.map { CGSize(width: $0.width / pillSize.width, height: $0.height / pillSize.height) } ?? CGSize(width: 1, height: 1)
        panel.orderFrontRegardless()
        // Let the hidden state render first so the entrance animates.
        DispatchQueue.main.async { [weak self] in
            self?.model.isVisible = true
        }
    }

    func hide() {
        model.isVisible = false
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Tokens.Motion.pillCollapseDuration + 0.05))
            guard !Task.isCancelled else { return }
            self?.panel.orderOut(nil)
        }
    }

    #if DEBUG
    var debugPanel: NSWindow { panel }
    #endif
}
