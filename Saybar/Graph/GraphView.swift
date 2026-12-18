import AppKit
import QuartzCore

/// Draws the graph with Core Animation layers and handles its gestures.
/// Hubs are glowing orbs and notes glowing dots, both from shared sprites; spokes fade
/// out from their hub; panning and zooming only move one layer, so 1,000 notes stay smooth.
///
/// Split by job: this file holds data, layers, drawing and the view transform; `+Focus` hover,
/// selection and dimming; `+Motion` entrance, idle drift and the new-note spark; `+Input` mouse,
/// keyboard and the link menu.
final class GraphView: NSView {
    struct Actions {
        var selectNote: (UUID?) -> Void
        var selectCategory: (UUID) -> Void
        var link: (UUID, UUID) -> Void
        var confirmLink: (UUID, UUID) -> Void
        var removeLink: (UUID, UUID) -> Void
        /// The first line of a note, for the hover card.
        var noteTitle: (UUID) -> String?
        /// The pointer reached a hub: a very soft tick.
        var hoverHub: () -> Void
    }

    var actions: Actions?

    private(set) var data = GraphData()
    var positions: [CGPoint] = []
    var adjacency: [[Int]] = []
    var selectedNoteID: UUID?
    var hovered: Int?
    var showsAllSuggestions = false

    // View transform: world origin sits at the view centre plus `pan`, scaled by `zoom`.
    var zoom: CGFloat = 1
    var pan: CGPoint = .zero
    var needsFit = true
    /// Where the view was before it centred on a selected note, until the user moves it.
    var panBeforeCentring: CGPoint?

    // Layers, back to front
    let world = CALayer()
    let spokesLayer = CALayer()
    let allSuggestionsLayer = CAShapeLayer()
    let confirmedLayer = CAShapeLayer()
    let focusLayer = CALayer()
    let hubsLayer = CALayer()
    let notesLayer = CALayer()
    let labelsLayer = CALayer()
    let dragLayer = CAShapeLayer()
    let dropLayer = CAShapeLayer()
    var spokeLayers: [Int: CAShapeLayer] = [:]
    var nodeLayers: [Int: CALayer] = [:]
    var labelLayers: [Int: CATextLayer] = [:]
    let selectionRing = CAShapeLayer()
    let sprites = GraphSprites()

    // Motion
    var hasEntered = false
    var driftIsOn = false
    /// Debug builds: keep drifting for benchmarks even when the window isn't key.
    var forceDriftForDebug = false
    var windowObservers: [NSObjectProtocol] = []
    lazy var hoverCard = GraphHoverCardHost()

    // Gestures
    enum Press {
        case none
        case background(last: CGPoint)
        case note(Int)
        case hub(Int)
        case edge(Int)
    }

    var press: Press = .none
    var pressStart: CGPoint = .zero
    var didDrag = false
    var menuEdge: (UUID, UUID)?
    /// The note a dragged link is snapped to, for the haptic as it snaps.
    var linkSnapTarget: Int?

    static let inboxColorKey = -1

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        setUpLayers()
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(Strings.Notes.graph)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var acceptsFirstResponder: Bool { true }

    // MARK: Data

    /// Shows a graph at the given positions, optionally easing from where nodes are now.
    func apply(_ data: GraphData, positions newPositions: [SIMD2<Double>], animated: Bool) {
        let previous = self.data
        let sameNodes = data.nodes.map(\.id) == previous.nodes.map(\.id)
        positions = newPositions.map { CGPoint(x: $0.x, y: $0.y) }
        let changed = !sameNodes || data != previous
        if changed {
            self.data = data
            adjacency = Self.adjacency(for: data)
            hovered = nil
            hideHoverCard()
            rebuildLayers()
        }
        let animate = animated && sameNodes && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if needsFit, bounds.width > 0 {
            fitToView()
            needsFit = false
        }
        drawGeometry(animated: animate)
        if changed {
            if !hasEntered, !data.isEmpty {
                hasEntered = true
                playEntrance()
            } else if let arrival = Self.singleNewNote(in: data, comparedTo: previous) {
                sendSpark(to: arrival)
            }
            updateDrift()
            refreshFocus()
        }
    }

    func setSelectedNote(_ id: UUID?) {
        guard id != selectedNoteID else { return }
        selectedNoteID = id
        refreshFocus()
        guard let id, let index = data.index(of: .note(id)) else {
            returnFromCentring()
            return
        }
        pulseSelection(at: index)
        centre(on: index)
    }

    func setShowsAllSuggestions(_ shows: Bool) {
        guard shows != showsAllSuggestions else { return }
        showsAllSuggestions = shows
        drawAllSuggestions()
    }

    // MARK: Layout of the view

    override func layout() {
        super.layout()
        if needsFit, !positions.isEmpty {
            fitToView()
            needsFit = false
        }
        applyTransform()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        sprites.reset()
        applyColors()
    }

    private func setUpLayers() {
        guard let root = layer else { return }
        world.anchorPoint = .zero
        root.addSublayer(world)
        for sublayer in [spokesLayer, allSuggestionsLayer, confirmedLayer, focusLayer, hubsLayer, notesLayer, labelsLayer, dragLayer, dropLayer] {
            world.addSublayer(sublayer)
        }
        for line in [allSuggestionsLayer, confirmedLayer, dragLayer, dropLayer, selectionRing] {
            line.fillColor = nil
        }
        applyColors()
    }

    private func rebuildLayers() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in Array(spokeLayers.values) + Array(nodeLayers.values) + Array(labelLayers.values) {
            layer.removeFromSuperlayer()
        }
        selectionRing.removeFromSuperlayer()
        spokeLayers = [:]
        nodeLayers = [:]
        labelLayers = [:]
        for (index, node) in data.nodes.enumerated() {
            let sprite = CALayer()
            sprite.contentsGravity = .resize
            nodeLayers[index] = sprite
            switch node.kind {
            case .note:
                notesLayer.addSublayer(sprite)
            case .category(let name, _, _):
                hubsLayer.addSublayer(sprite)
                let spokes = CAShapeLayer()
                spokes.fillColor = nil
                spokes.mask = CAGradientLayer.spokeFade()
                spokesLayer.addSublayer(spokes)
                spokeLayers[index] = spokes
                let label = CATextLayer()
                label.string = name
                label.font = Tokens.Typography.graphLabelNS
                label.fontSize = Tokens.Typography.graphLabelNS.pointSize
                label.contentsScale = window?.backingScaleFactor ?? 2
                label.anchorPoint = CGPoint(x: 0, y: 0.5)
                // Measured from the font, once. `preferredFrameSize()` would include the label's
                // own 1/zoom transform and shrink the box (cropping the name) when zoomed in.
                label.bounds = CGRect(origin: .zero, size: Self.labelSize(name))
                label.alignmentMode = .left
                labelsLayer.addSublayer(label)
                labelLayers[index] = label
            }
        }
        applyColors()
        CATransaction.commit()
    }

    // MARK: Drawing

    /// The dot or orb's diameter, without its glow.
    func diameter(_ index: Int) -> CGFloat {
        switch data.nodes[index].kind {
        case .note:
            return index == hovered ? Tokens.Metrics.graphNoteHoverDiameter : Tokens.Metrics.graphNoteDiameter
        case .category(_, _, let count):
            return CGFloat(GraphGeometry.hubDiameter(
                noteCount: count,
                minimum: Double(Tokens.Metrics.graphHubMinDiameter),
                maximum: Double(Tokens.Metrics.graphHubMaxDiameter),
                fullAt: Tokens.Metrics.graphHubFullAt
            ))
        }
    }

    func radius(_ index: Int) -> CGFloat {
        diameter(index) / 2
    }

    /// The sprite's size: the dot or orb plus its glow.
    func spriteSize(_ index: Int) -> CGFloat {
        diameter(index) * (data.nodes[index].isCategory ? Tokens.Metrics.graphHubBloomScale : Tokens.Metrics.graphNoteGlowScale)
    }

    func drawGeometry(animated: Bool) {
        guard positions.count == data.nodes.count else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        if animated {
            CATransaction.setAnimationDuration(Tokens.Motion.graphSettleDuration)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        }
        for (index, sprite) in nodeLayers {
            let side = spriteSize(index)
            sprite.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            sprite.position = positions[index]
        }
        drawSpokes(animated: animated)
        setPath(confirmedLayer, linksPath(.confirmed), animated: animated)
        drawAllSuggestions()
        positionLabels()
        placeSelectionRing()
        CATransaction.commit()
    }

    /// Each hub's spokes are one path in its colour, faded out from the hub by a round mask.
    private func drawSpokes(animated: Bool) {
        var paths: [Int: CGMutablePath] = [:]
        var reach: [Int: CGFloat] = [:]
        for edge in data.edges {
            guard case .membership(let isPrimary) = edge.kind else { continue }
            let path = paths[edge.b] ?? CGMutablePath()
            path.move(to: positions[edge.b])
            path.addLine(to: positions[edge.a])
            paths[edge.b] = path
            // The fade reaches the hub's own notes; a far-off secondary filing fades out on the way.
            guard isPrimary else { continue }
            reach[edge.b] = max(reach[edge.b] ?? 0, hypot(positions[edge.a].x - positions[edge.b].x, positions[edge.a].y - positions[edge.b].y))
        }
        for (hub, spokes) in spokeLayers {
            setPath(spokes, paths[hub] ?? CGMutablePath(), animated: animated)
            let fade = (reach[hub] ?? 0) * 1.05 + diameter(hub)
            spokes.mask?.frame = CGRect(x: positions[hub].x - fade, y: positions[hub].y - fade, width: 2 * fade, height: 2 * fade)
        }
    }

    func drawAllSuggestions() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        allSuggestionsLayer.path = showsAllSuggestions ? linksPath(.suggested) : nil
        allSuggestionsLayer.marchDashes(zoom: zoom, on: showsAllSuggestions)
        CATransaction.commit()
    }

    func setPath(_ layer: CAShapeLayer, _ path: CGPath, animated: Bool) {
        if animated, let old = layer.presentation()?.path ?? layer.path {
            let animation = CABasicAnimation(keyPath: "path")
            animation.fromValue = old
            animation.toValue = path
            animation.duration = Tokens.Motion.graphSettleDuration
            animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
            layer.add(animation, forKey: "path")
        }
        layer.path = path
    }

    func linksPath(_ kind: GraphEdge.Kind, touching index: Int? = nil) -> CGPath {
        let path = CGMutablePath()
        guard positions.count == data.nodes.count else { return path }
        for edge in data.edges where edge.kind == kind && (index == nil || edge.a == index || edge.b == index) {
            path.move(to: positions[edge.a])
            path.addLine(to: positions[edge.b])
        }
        return path
    }

    func positionLabels() {
        for (index, label) in labelLayers where index < positions.count {
            label.position = CGPoint(x: positions[index].x + radius(index) + Tokens.Metrics.graphLabelGap / zoom, y: positions[index].y)
            label.setAffineTransform(CGAffineTransform(scaleX: 1 / zoom, y: 1 / zoom))
        }
    }

    func applyColors() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        allSuggestionsLayer.strokeColor = color(Tokens.Palette.inkNS, alpha: Tokens.Metrics.graphSuggestedAlpha)
        confirmedLayer.strokeColor = color(Tokens.Palette.inkNS, alpha: Tokens.Metrics.graphConfirmedAlpha)
        selectionRing.strokeColor = color(Tokens.Palette.accentNS)
        dragLayer.strokeColor = color(Tokens.Palette.accentNS)
        dropLayer.strokeColor = color(Tokens.Palette.accentNS)
        for (index, sprite) in nodeLayers {
            switch data.nodes[index].kind {
            case .note(let colorIndex):
                let key = colorIndex ?? Self.inboxColorKey
                sprite.contents = sprites.note(key, color: noteColor(key))
            case .category(_, let colorIndex, _):
                sprite.contents = sprites.hub(colorIndex, color: color(Tokens.Palette.categoryNS(colorIndex)))
                spokeLayers[index]?.strokeColor = color(Tokens.Palette.categoryNS(colorIndex), alpha: Tokens.Metrics.graphSpokeAlpha)
            }
        }
        for label in labelLayers.values {
            label.foregroundColor = color(Tokens.Palette.inkNS)
        }
        CATransaction.commit()
        applyTransform()
        refreshFocus()
    }

    func noteColor(_ key: Int) -> CGColor {
        key == Self.inboxColorKey
            ? color(Tokens.Palette.inkNS, alpha: Tokens.Metrics.graphInboxNoteAlpha)
            : color(Tokens.Palette.categoryNS(key))
    }

    func color(_ named: NSColor, alpha: CGFloat = 1) -> CGColor {
        var resolved = named.cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance {
            resolved = named.withAlphaComponent(named.alphaComponent * alpha).cgColor
        }
        return resolved
    }

    // MARK: View transform

    func applyTransform() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        world.position = CGPoint(x: bounds.midX + pan.x, y: bounds.midY + pan.y)
        world.setAffineTransform(CGAffineTransform(scaleX: zoom, y: zoom))
        let line = Tokens.Metrics.graphLineWidth / zoom
        confirmedLayer.lineWidth = line
        allSuggestionsLayer.lineWidth = line
        allSuggestionsLayer.marchDashes(zoom: zoom, on: showsAllSuggestions)
        for spokes in spokeLayers.values {
            spokes.lineWidth = Tokens.Metrics.graphSpokeWidth / zoom
        }
        for layer in [dragLayer, dropLayer, selectionRing] {
            layer.lineWidth = Tokens.Metrics.graphSelectionWidth / zoom
        }
        for case let shape as CAShapeLayer in focusLayer.sublayers ?? [] {
            shape.lineWidth = shape.name == FocusLine.spoke ? Tokens.Metrics.graphSpokeWidth / zoom : line
            if shape.name == FocusLine.suggested { shape.marchDashes(zoom: zoom, on: true) }
        }
        positionLabels()
        placeSelectionRing()
        CATransaction.commit()
        positionHoverCard()
    }

    func fitToView() {
        guard !positions.isEmpty, bounds.width > 0, bounds.height > 0 else { return }
        var box = CGRect(origin: positions[0], size: .zero)
        for (index, point) in positions.enumerated() {
            let r = radius(index)
            box = box.union(CGRect(x: point.x - r, y: point.y - r, width: 2 * r, height: 2 * r))
        }
        let margin = Tokens.Metrics.graphFitMargin
        let scale = min((bounds.width - 2 * margin) / max(box.width, 1), (bounds.height - 2 * margin) / max(box.height, 1))
        zoom = min(max(scale, Tokens.Metrics.graphMinZoom), Tokens.Metrics.graphFitMaxZoom)
        pan = CGPoint(x: -box.midX * zoom, y: -box.midY * zoom)
        applyTransform()
    }

    func zoom(by factor: CGFloat, around viewPoint: CGPoint) {
        let anchor = worldPoint(viewPoint)
        zoom = min(max(zoom * factor, Tokens.Metrics.graphMinZoom), Tokens.Metrics.graphMaxZoom)
        pan = CGPoint(x: viewPoint.x - bounds.midX - anchor.x * zoom, y: viewPoint.y - bounds.midY - anchor.y * zoom)
        world.removeAnimation(forKey: "centre")
        panBeforeCentring = nil
        applyTransform()
    }

    func worldPoint(_ viewPoint: CGPoint) -> CGPoint {
        CGPoint(x: (viewPoint.x - bounds.midX - pan.x) / zoom, y: (viewPoint.y - bounds.midY - pan.y) / zoom)
    }

    func viewPoint(_ worldPoint: CGPoint) -> CGPoint {
        CGPoint(x: bounds.midX + pan.x + worldPoint.x * zoom, y: bounds.midY + pan.y + worldPoint.y * zoom)
    }

    // MARK: Helpers

    func noteID(_ index: Int) -> UUID? {
        if case .note(let id) = data.nodes[index].id { id } else { nil }
    }

    func categoryID(_ index: Int) -> UUID? {
        if case .category(let id) = data.nodes[index].id { id } else { nil }
    }

    /// The on-screen size of a category's name label.
    func labelSizeOnScreen(forCategory id: UUID) -> CGSize? {
        guard let index = data.index(of: .category(id)), let label = labelLayers[index] else { return nil }
        let scale = label.affineTransform().a * zoom
        return CGSize(width: label.bounds.width * scale, height: label.bounds.height * scale)
    }

    static func labelSize(_ text: String) -> CGSize {
        let size = (text as NSString).size(withAttributes: [.font: Tokens.Typography.graphLabelNS])
        return CGSize(width: ceil(size.width) + Tokens.Metrics.graphLabelPadding, height: ceil(size.height))
    }

    static func adjacency(for data: GraphData) -> [[Int]] {
        var neighbours = Array(repeating: [Int](), count: data.nodes.count)
        for edge in data.edges {
            neighbours[edge.a].append(edge.b)
            neighbours[edge.b].append(edge.a)
        }
        return neighbours
    }

    /// One note added and nothing else changed: a capture while the graph is open.
    static func singleNewNote(in data: GraphData, comparedTo previous: GraphData) -> Int? {
        guard !previous.isEmpty else { return nil }
        let before = Set(previous.nodes.map(\.id))
        let added = data.nodes.indices.filter { !before.contains(data.nodes[$0].id) }
        guard added.count == 1, !data.nodes[added[0]].isCategory, data.nodes.count == previous.nodes.count + 1 else { return nil }
        return added[0]
    }

    #if DEBUG
    /// Times the operations that happen while using the graph: a full redraw, a hover, and a
    /// pan-and-zoom step including the commit to the render server.
    func debugBenchmark() -> [String: Double] {
        func milliseconds(_ repeats: Int, _ body: () -> Void) -> Double {
            let start = CACurrentMediaTime()
            for _ in 0..<repeats { body() }
            return (CACurrentMediaTime() - start) * 1000 / Double(repeats)
        }
        let centre = CGPoint(x: bounds.midX, y: bounds.midY)
        let busiest = adjacency.indices.max { adjacency[$0].count < adjacency[$1].count } ?? 0
        let note = data.nodes.indices.first { !data.nodes[$0].isCategory } ?? 0
        var result: [String: Double] = [:]
        result["fullRedrawMs"] = milliseconds(5) { drawGeometry(animated: false); CATransaction.flush() }
        result["hoverNoteMs"] = milliseconds(20) { updateHover(note); updateHover(nil); CATransaction.flush() }
        result["hoverBusiestHubMs"] = milliseconds(5) { updateHover(busiest); updateHover(nil); CATransaction.flush() }
        result["panZoomStepMs"] = milliseconds(200) {
            zoom(by: 1.01, around: centre)
            pan.x += 1
            applyTransform()
            CATransaction.flush()
        }
        fitToView()
        return result
    }
    #endif
}

/// Names for the lines drawn on top for the focused node, so zooming can resize them.
enum FocusLine {
    static let spoke = "spoke"
    static let link = "link"
    static let suggested = "suggested"
}

extension CAGradientLayer {
    /// A round mask that fades a hub's spokes from full strength at the hub to nothing.
    static func spokeFade() -> CAGradientLayer {
        let fade = CAGradientLayer()
        fade.type = .radial
        fade.colors = [NSColor.white.cgColor, NSColor.white.withAlphaComponent(0).cgColor]
        fade.startPoint = CGPoint(x: 0.5, y: 0.5)
        fade.endPoint = CGPoint(x: 1, y: 1)
        return fade
    }
}

extension CAShapeLayer {
    /// Dashed and slowly marching while `on`, sized to stay constant on screen at any zoom.
    func marchDashes(zoom: CGFloat, on: Bool) {
        guard on else {
            lineDashPattern = nil
            removeAnimation(forKey: "march")
            return
        }
        let dash = Tokens.Metrics.graphDash / zoom
        lineDashPattern = [NSNumber(value: Double(dash)), NSNumber(value: Double(dash))]
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let march = CABasicAnimation(keyPath: "lineDashPhase")
        march.fromValue = 0
        march.toValue = -2 * dash
        march.duration = Tokens.Motion.graphDashCycle
        march.repeatCount = .infinity
        add(march, forKey: "march")
    }
}
