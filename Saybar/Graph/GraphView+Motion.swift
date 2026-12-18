import AppKit
import QuartzCore

/// The graph's motion: hubs fade in and their notes bloom outward on arrival;
/// every node wanders a point or two while the window is key; a note captured while the graph
/// is open arrives as a spark. All of it is handed to Core Animation, so it costs no CPU per
/// frame. Under Reduce Motion everything just fades.
extension GraphView {
    var reducesMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    // MARK: Entrance

    func playEntrance() {
        guard positions.count == data.nodes.count else { return }
        let now = CACurrentMediaTime()
        var primaryHub: [Int: Int] = [:]
        for edge in data.edges {
            if case .membership(isPrimary: true) = edge.kind { primaryHub[edge.a] = edge.b }
        }
        let notes = data.nodes.indices.filter { !data.nodes[$0].isCategory }
        let distances = notes.map { note -> Double in
            let from = primaryHub[note].map { positions[$0] } ?? .zero
            return Double(hypot(positions[note].x - from.x, positions[note].y - from.y))
        }
        let delays = GraphGeometry.entranceDelays(distances: distances, start: Tokens.Motion.graphBloomStart, spread: Tokens.Motion.graphBloomSpread)

        CATransaction.begin()
        for (index, sprite) in nodeLayers where data.nodes[index].isCategory {
            sprite.add(fadeIn(at: now, duration: Tokens.Motion.graphHubFadeIn), forKey: "entrance")
        }
        for label in labelLayers.values {
            label.add(fadeIn(at: now, duration: Tokens.Motion.graphHubFadeIn), forKey: "entrance")
        }
        for (rank, note) in notes.enumerated() {
            nodeLayers[note]?.add(reducesMotion ? fadeIn(at: now, duration: Tokens.Motion.graphHubFadeIn) : bloom(at: now + delays[rank]), forKey: "entrance")
        }
        let linesFade = Tokens.Motion.graphBloomSpread + Tokens.Motion.graphBloomDuration
        for lines in [spokesLayer, confirmedLayer, allSuggestionsLayer] as [CALayer] {
            lines.add(fadeIn(at: now + Tokens.Motion.graphBloomStart, duration: linesFade), forKey: "entrance")
        }
        CATransaction.commit()
    }

    /// From transparent to whatever opacity the layer has now (dimmed nodes stay dimmed).
    private func fadeIn(at time: CFTimeInterval, duration: TimeInterval) -> CAAnimation {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.beginTime = time
        fade.duration = duration
        fade.fillMode = .backwards
        return fade
    }

    private func bloom(at time: CFTimeInterval) -> CAAnimation {
        let grow = CABasicAnimation(keyPath: "transform.scale")
        grow.fromValue = Tokens.Motion.graphBloomFromScale
        grow.toValue = 1
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        let group = CAAnimationGroup()
        group.animations = [grow, fade]
        group.beginTime = time
        group.duration = Tokens.Motion.graphBloomDuration
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.fillMode = .backwards
        return group
    }

    // MARK: Idle drift

    /// Starts or stops the wander: on while the window is key and motion is allowed.
    func updateDrift() {
        let drifts = hasEntered && (window?.isKeyWindow == true || forceDriftForDebug) && !reducesMotion
        driftIsOn = drifts
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, sprite) in nodeLayers {
            sprite.removeAnimation(forKey: "driftX")
            sprite.removeAnimation(forKey: "driftY")
            guard drifts else { continue }
            let drift = GraphGeometry.drift(
                for: index,
                amplitude: Tokens.Metrics.graphDriftAmplitude,
                shortestPeriod: Tokens.Metrics.graphDriftShortestPeriod,
                longestPeriod: Tokens.Metrics.graphDriftLongestPeriod
            )
            sprite.add(wander("transform.translation.x", by: drift.dx, period: drift.periodX, phase: drift.phase), forKey: "driftX")
            sprite.add(wander("transform.translation.y", by: drift.dy, period: drift.periodY, phase: 1 - drift.phase), forKey: "driftY")
        }
        CATransaction.commit()
    }

    private func wander(_ keyPath: String, by amount: Double, period: Double, phase: Double) -> CAAnimation {
        let wander = CABasicAnimation(keyPath: keyPath)
        wander.fromValue = -amount
        wander.toValue = amount
        wander.isAdditive = true
        wander.duration = period / 2
        wander.autoreverses = true
        wander.repeatCount = .infinity
        wander.timeOffset = phase * period
        wander.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return wander
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        windowObservers.forEach(NotificationCenter.default.removeObserver)
        windowObservers = []
        guard let window else { return }
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            windowObservers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateDrift() }
            })
        }
        windowObservers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateDrift() }
        })
        updateDrift()
    }

    // MARK: Spark

    /// A note captured while the graph is open flies in from the top as a spark and becomes its dot.
    func sendSpark(to index: Int) {
        guard !reducesMotion, index < positions.count, let dot = nodeLayers[index] else { return }
        let now = CACurrentMediaTime()
        let start = worldPoint(CGPoint(x: bounds.midX, y: bounds.maxY))
        let end = positions[index]
        let spark = CALayer()
        spark.contents = sprites.spark(color: color(Tokens.Palette.inkNS))
        let side = Tokens.Metrics.graphSparkDiameter * Tokens.Metrics.graphNoteGlowScale
        spark.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        spark.position = end
        spark.opacity = 0
        notesLayer.addSublayer(spark)

        let path = CGMutablePath()
        path.move(to: start)
        path.addQuadCurve(to: end, control: CGPoint(x: (start.x + end.x) / 2 + (end.y - start.y) * 0.25, y: (start.y + end.y) / 2))
        let travel = CAKeyframeAnimation(keyPath: "position")
        travel.path = path
        travel.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        let glow = CAKeyframeAnimation(keyPath: "opacity")
        glow.values = [0, 1, 1, 0]
        glow.keyTimes = [0, 0.15, 0.8, 1]
        let flight = CAAnimationGroup()
        flight.animations = [travel, glow]
        flight.duration = Tokens.Motion.graphSparkDuration

        CATransaction.begin()
        CATransaction.setCompletionBlock { spark.removeFromSuperlayer() }
        spark.add(flight, forKey: "spark")
        dot.add(fadeIn(at: now + Tokens.Motion.graphSparkDuration * 0.8, duration: Tokens.Motion.graphHoverGrow), forKey: "arrival")
        CATransaction.commit()
    }
}
