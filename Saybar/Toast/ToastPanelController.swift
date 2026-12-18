import AppKit

/// Places the toast stack in a corner of the active screen and sizes its panel to the stack, so the
/// rest of the screen stays clickable.
final class ToastPanelController: ToastPresenting {
    private let center: ToastCenter
    private let preferences: Preferences
    private let panel = FloatingPanel(allowsKey: true)

    private var position: ToastPosition
    private var screen: NSScreen?
    private var contentHeight: CGFloat = 0
    private var appliedHeight: CGFloat = 0
    private var hideTask: Task<Void, Never>?
    private var shrinkTask: Task<Void, Never>?

    init(center: ToastCenter, preferences: Preferences) {
        self.center = center
        self.preferences = preferences
        position = preferences.toastPosition
        // Key only when a text field inside needs it (naming a new category).
        panel.becomesKeyOnlyIfNeeded = true
        installContent()
    }

    func toastsDidChange(isEmpty: Bool, added: Bool) {
        if isEmpty {
            scheduleHide()
            return
        }
        hideTask?.cancel()
        if added && !panel.isVisible {
            screen = ScreenLocator.activeScreen()
            if position != preferences.toastPosition {
                position = preferences.toastPosition
                installContent()
            }
        }
        layout()
        panel.orderFrontRegardless()
    }

    // MARK: Private

    private var panelWidth: CGFloat {
        Tokens.Metrics.toastWidth + Tokens.Metrics.toastEdgeInset + Tokens.Metrics.shadowMargin
    }

    private func installContent() {
        let hosting = FirstClickHostingView(rootView: ToastStackView(
            center: center,
            position: position,
            onHeightChange: { [weak self] height in
                DispatchQueue.main.async { self?.contentHeightChanged(height) }
            }
        ))
        hosting.sizingOptions = []
        panel.contentView = hosting
    }

    /// Grow at once so an arriving toast is never clipped; shrink after the leaving one has faded.
    private func contentHeightChanged(_ height: CGFloat) {
        contentHeight = height
        shrinkTask?.cancel()
        if height >= appliedHeight {
            layout()
        } else {
            shrinkTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(Tokens.Motion.leaveDuration + 0.05))
                guard !Task.isCancelled else { return }
                self?.layout()
            }
        }
    }

    private func layout() {
        guard let screen = screen ?? ScreenLocator.activeScreen() else { return }
        let visible = screen.visibleFrame
        let height = max(contentHeight, 1)
        let x = position.isLeading ? visible.minX : visible.maxX - panelWidth
        let y = position.isBottom ? visible.minY : visible.maxY - height
        appliedHeight = height
        panel.setFrame(NSRect(x: x, y: y, width: panelWidth, height: height), display: true)
    }

    private func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Tokens.Motion.leaveDuration + 0.1))
            guard !Task.isCancelled, let self, self.center.toasts.isEmpty else { return }
            self.panel.orderOut(nil)
            self.screen = nil
        }
    }
}
