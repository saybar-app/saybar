import AppKit
import Combine
import SwiftUI

/// A category's colour slot and how many notes it holds.
struct SceneCategory: Equatable {
    let colorIndex: Int
    let noteCount: Int
}

/// The living colour field behind the Notes window: blooms in the categories'
/// own colours drift slowly, and choosing a category eases the scene toward its colour. It holds
/// still when the window isn't key, in Low Power Mode, and under Reduce Motion.
struct SceneBackdrop: View {
    let categories: [SceneCategory]
    /// The colour slot of the category being viewed, if any.
    let focus: Int?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.controlActiveState) private var activeState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    private var drifts: Bool {
        #if DEBUG
        // `-SaybarDebugSceneAlwaysDrift YES` and `-SaybarDebugSceneStill YES` for CPU measurements.
        if UserDefaults.standard.bool(forKey: "SaybarDebugSceneAlwaysDrift") { return true }
        if UserDefaults.standard.bool(forKey: "SaybarDebugSceneStill") { return false }
        #endif
        return activeState == .key && !reduceMotion && !isLowPower
    }

    var body: some View {
        SceneLayerBackdrop(palette: palette, drifts: drifts)
            .ignoresSafeArea()
            .accessibilityHidden(true)
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)) { _ in
                isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
    }

    private var palette: ScenePalette.Palette {
        let dark = colorScheme == .dark
        let rgb = { (color: NSColor) in Tokens.Palette.sRGB(color, dark: dark) }
        return ScenePalette.palette(
            base: rgb(Tokens.Palette.sceneBaseNS),
            sources: categories.map { .init(color: rgb(Tokens.Palette.categoryNS($0.colorIndex)), noteCount: $0.noteCount) },
            defaults: Tokens.Scene.defaultBloomSlots.map { rgb(Tokens.Palette.categoryNS($0)) },
            focus: focus.map { rgb(Tokens.Palette.categoryNS($0)) },
            accent: rgb(Tokens.Palette.accentNS),
            strength: dark ? Tokens.Scene.darkStrength : Tokens.Scene.lightStrength,
            limit: Tokens.Scene.maxCategoryBlooms,
            minimumBlooms: Tokens.Scene.minimumBlooms
        )
    }
}

private struct SceneLayerBackdrop: NSViewRepresentable {
    let palette: ScenePalette.Palette
    let drifts: Bool

    func makeNSView(context: Context) -> SceneLayerView {
        SceneLayerView()
    }

    func updateNSView(_ view: SceneLayerView, context: Context) {
        view.update(palette: palette, drifts: drifts)
    }
}

/// The scene drawn by Core Animation: a base colour and soft radial blooms. Drift and colour
/// changes are animations handed to Core Animation once, so the app does no work per frame (a
/// SwiftUI mesh redrawn on a timer cost 10–22% CPU, measured 10 December 2026).
final class SceneLayerView: NSView {
    private let root = CALayer()
    private let blooms: [CAGradientLayer]
    private var palette: ScenePalette.Palette?
    private var clock = SceneClock()
    private var drifts = false

    override init(frame: NSRect) {
        blooms = (0...SceneBlooms.categoryAnchors.count).map { _ in
            let bloom = CAGradientLayer()
            bloom.type = .radial
            bloom.startPoint = CGPoint(x: 0.5, y: 0.5)
            bloom.endPoint = CGPoint(x: 1, y: 1)
            bloom.locations = SceneBlooms.falloffLocations.map { NSNumber(value: $0) }
            return bloom
        }
        super.init(frame: frame)
        root.isGeometryFlipped = true
        blooms.forEach(root.addSublayer)
        layer = root
        wantsLayer = true
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func update(palette: ScenePalette.Palette, drifts: Bool) {
        if palette != self.palette {
            paint(palette, animated: self.palette != nil)
            self.palette = palette
        }
        if drifts != self.drifts {
            self.drifts = drifts
            clock.setRunning(drifts, at: .now)
            place()
        }
    }

    override func layout() {
        super.layout()
        place()
    }

    private var size: SceneBlooms.Point {
        SceneBlooms.Point(Double(bounds.width), Double(bounds.height))
    }

    /// Sizes and positions the blooms and, while drifting, hands Core Animation one loop of the
    /// drift starting where the clock stands.
    private func place() {
        guard size.x > 0, size.y > 0 else { return }
        let radius = Tokens.Scene.bloomRadius * (size * size).sum().squareRoot()
        let period = Tokens.Scene.cyclePeriod
        let elapsed = clock.elapsed(at: .now)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, bloom) in blooms.enumerated() {
            let anchor = index < SceneBlooms.categoryAnchors.count ? SceneBlooms.categoryAnchors[index] : SceneBlooms.accentAnchor
            let position = { (time: TimeInterval) -> NSValue in
                let p = SceneBlooms.position(of: anchor, index: index, elapsed: time, period: period, drift: Tokens.Scene.drift) * self.size
                return NSValue(point: NSPoint(x: p.x, y: p.y))
            }
            bloom.bounds = CGRect(x: 0, y: 0, width: 2 * radius, height: 2 * radius)
            bloom.position = position(elapsed).pointValue
            bloom.removeAnimation(forKey: "drift")
            guard drifts else { continue }
            let drift = CAKeyframeAnimation(keyPath: "position")
            let steps = Tokens.Scene.driftKeyframes
            drift.values = (0...steps).map { position(period * Double($0) / Double(steps)) }
            drift.calculationMode = .cubic
            drift.duration = period
            drift.repeatCount = .infinity
            drift.timeOffset = elapsed.truncatingRemainder(dividingBy: period)
            drift.isRemovedOnCompletion = false
            bloom.add(drift, forKey: "drift")
        }
        CATransaction.commit()
    }

    /// Sets each bloom's colours, easing from what's on screen when `animated`.
    private func paint(_ palette: ScenePalette.Palette, animated: Bool) {
        let ease = CAMediaTimingFunction(name: .easeInEaseOut)
        func set(_ layer: CALayer, _ keyPath: String, _ value: Any, apply: () -> Void) {
            if animated {
                let change = CABasicAnimation(keyPath: keyPath)
                change.fromValue = layer.presentation()?.value(forKeyPath: keyPath) ?? layer.value(forKeyPath: keyPath)
                change.toValue = value
                change.duration = Tokens.Scene.transitionDuration
                change.timingFunction = ease
                layer.add(change, forKey: keyPath)
            }
            apply()
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let base = Self.cgColor(palette.base, alpha: 1)
        set(root, "backgroundColor", base) { root.backgroundColor = base }
        for (index, layer) in blooms.enumerated() {
            let bloom: ScenePalette.Bloom
            if index == blooms.count - 1 {
                bloom = palette.accent
            } else if index < palette.blooms.count {
                bloom = palette.blooms[index]
            } else {
                bloom = ScenePalette.Bloom(color: palette.base, strength: 0)
            }
            let colors = SceneBlooms.falloffOpacity.map { Self.cgColor(bloom.color, alpha: bloom.strength * $0) }
            set(layer, "colors", colors) { layer.colors = colors }
        }
        CATransaction.commit()
    }

    private static func cgColor(_ rgb: ScenePalette.RGB, alpha: Double) -> CGColor {
        CGColor(srgbRed: rgb.x, green: rgb.y, blue: rgb.z, alpha: alpha)
    }
}
