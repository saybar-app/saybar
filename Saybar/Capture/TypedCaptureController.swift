import AppKit

/// Shows and hides the typed capture field. The field is centred near the top of the screen the
/// pointer is on, keeps its top edge and centre line fixed, and grows downward.
final class TypedCaptureController {
    /// Saves the text. Returns whether the field should close.
    private let onSubmit: (String) -> Bool
    /// Called when the user cancels with Escape.
    private let onCancel: () -> Void
    /// Called each time the field opens.
    var onShow: (() -> Void)?
    private var panel: FloatingPanel?
    private var model = TypedCaptureModel()
    /// Centre x and top y of the panel, in screen coordinates.
    private var anchor: NSPoint = .zero
    private var resignObserver: NSObjectProtocol?

    init(onSubmit: @escaping (String) -> Bool, onCancel: @escaping () -> Void) {
        self.onSubmit = onSubmit
        self.onCancel = onCancel
    }

    func show() {
        if let panel, panel.isVisible {
            panel.makeKeyAndOrderFront(nil)
            return
        }
        guard let screen = ScreenLocator.activeScreen() else { return }

        model = TypedCaptureModel()
        let panel = self.panel ?? makePanel()
        self.panel = panel

        let hosting = FirstClickHostingView(rootView: TypedCaptureView(
            model: model,
            onSubmit: { [weak self] in self?.submit() },
            onCancel: { [weak self] in self?.cancel() },
            onSizeChange: { [weak self] size in
                DispatchQueue.main.async { self?.resize(to: size) }
            }
        ))
        hosting.sizingOptions = []
        panel.contentView = hosting

        let visible = screen.visibleFrame
        anchor = NSPoint(x: visible.midX, y: visible.maxY - Tokens.Metrics.captureTopInset + Tokens.Metrics.shadowMargin)
        resize(to: hosting.fittingSize)
        panel.makeKeyAndOrderFront(nil)
        onShow?()
    }

    private func cancel() {
        onCancel()
        close()
    }

    func close() {
        guard let panel else { return }
        panel.orderOut(nil)
        panel.contentView = nil
    }

    private func submit() {
        let text = model.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            close()
            return
        }
        if onSubmit(text) {
            close()
        }
    }

    private func resize(to size: CGSize) {
        guard let panel, size.width > 0, size.height > 0 else { return }
        let origin = NSPoint(x: (anchor.x - size.width / 2).rounded(), y: anchor.y - size.height)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }

    private func makePanel() -> FloatingPanel {
        let panel = FloatingPanel(allowsKey: true)
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.panelResignedKey() }
        }
        return panel
    }

    /// Clicking elsewhere closes an empty field. A field with text stays, so nothing typed is lost.
    private func panelResignedKey() {
        guard model.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        close()
    }
}
