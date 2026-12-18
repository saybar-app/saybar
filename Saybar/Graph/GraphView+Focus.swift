import AppKit
import QuartzCore

/// Hover and selection: the focused node and its neighbours stay bright and
/// everything else dims to 15%; its suggested links appear, dashed and marching; a hovered note
/// grows and shows its first line on a glass card; a selected note gets a marigold ring that pulses
/// once, and the view eases to centre it beside the detail card.
extension GraphView {
    /// The node whose neighbourhood is lit: the hovered one, else the selected note.
    var focus: Int? {
        hovered ?? selectedNoteID.flatMap { data.index(of: .note($0)) }
    }

    func updateHover(_ index: Int?) {
        guard index != hovered else { return }
        guard positions.count == data.nodes.count else { return }
        let previous = hovered
        hovered = index
        CATransaction.begin()
        CATransaction.setAnimationDuration(Tokens.Motion.graphHoverGrow)
        for changed in [previous, index].compactMap({ $0 }) where !data.nodes[changed].isCategory {
            let side = spriteSize(changed)
            nodeLayers[changed]?.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        }
        CATransaction.commit()
        refreshFocus()
        if let index, data.nodes[index].isCategory {
            actions?.hoverHub()
        }
        if let index, !data.nodes[index].isCategory, let id = noteID(index), let title = actions?.noteTitle(id) {
            showHoverCard(title, at: index)
        } else {
            hideHoverCard()
        }
    }

    /// Dims everything outside the focus and draws the focus's lines bright on top.
    func refreshFocus() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        focusLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        guard let focus, focus < positions.count else {
            for layer in Array(nodeLayers.values) + Array(labelLayers.values) as [CALayer] { layer.opacity = 1 }
            for layer in [spokesLayer, confirmedLayer, allSuggestionsLayer] as [CALayer] { layer.opacity = 1 }
            CATransaction.commit()
            placeSelectionRing()
            return
        }
        let lit = Set([focus] + adjacency[focus])
        let dim = Float(Tokens.Metrics.graphDimmedAlpha)
        for (index, layer) in nodeLayers { layer.opacity = lit.contains(index) ? 1 : dim }
        for (index, label) in labelLayers { label.opacity = lit.contains(index) ? 1 : dim }
        for layer in [spokesLayer, confirmedLayer, allSuggestionsLayer] as [CALayer] { layer.opacity = dim }

        // The focus's spokes in their hub's colour, its confirmed links, and its suggestions.
        for edge in data.edges where edge.a == focus || edge.b == focus {
            guard case .membership = edge.kind, let hubColor = spokeLayers[edge.b]?.strokeColor else { continue }
            let line = CAShapeLayer()
            let path = CGMutablePath()
            path.move(to: positions[edge.b])
            path.addLine(to: positions[edge.a])
            line.path = path
            line.fillColor = nil
            line.strokeColor = hubColor.copy(alpha: Tokens.Metrics.graphFocusSpokeAlpha)
            line.lineWidth = Tokens.Metrics.graphSpokeWidth / zoom
            line.name = FocusLine.spoke
            focusLayer.addSublayer(line)
        }
        if data.nodes[focus].isCategory, let spokes = spokeLayers[focus] {
            let copy = CAShapeLayer()
            copy.path = spokes.path
            copy.fillColor = nil
            copy.strokeColor = spokes.strokeColor?.copy(alpha: Tokens.Metrics.graphFocusSpokeAlpha)
            copy.lineWidth = spokes.lineWidth
            copy.name = FocusLine.spoke
            focusLayer.addSublayer(copy)
        }
        let confirmed = CAShapeLayer()
        confirmed.path = linksPath(.confirmed, touching: focus)
        confirmed.fillColor = nil
        confirmed.strokeColor = confirmedLayer.strokeColor
        confirmed.lineWidth = confirmedLayer.lineWidth
        confirmed.name = FocusLine.link
        focusLayer.addSublayer(confirmed)
        let suggested = CAShapeLayer()
        suggested.path = linksPath(.suggested, touching: focus)
        suggested.fillColor = nil
        suggested.strokeColor = allSuggestionsLayer.strokeColor
        suggested.lineWidth = Tokens.Metrics.graphLineWidth / zoom
        suggested.marchDashes(zoom: zoom, on: true)
        suggested.name = FocusLine.suggested
        focusLayer.addSublayer(suggested)
        CATransaction.commit()
        placeSelectionRing()
    }

    // MARK: Selection

    /// The marigold ring rides on the selected note's sprite, so it drifts with it.
    func placeSelectionRing() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        guard let selectedNoteID, let index = data.index(of: .note(selectedNoteID)), let sprite = nodeLayers[index] else {
            selectionRing.removeFromSuperlayer()
            CATransaction.commit()
            return
        }
        if selectionRing.superlayer !== sprite { sprite.addSublayer(selectionRing) }
        let r = radius(index) + Tokens.Metrics.graphSelectionGap / zoom
        selectionRing.path = CGPath(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r), transform: nil)
        selectionRing.position = CGPoint(x: sprite.bounds.midX, y: sprite.bounds.midY)
        selectionRing.lineWidth = Tokens.Metrics.graphSelectionWidth / zoom
        CATransaction.commit()
    }

    /// One soft ring that grows out from the newly selected note and fades.
    func pulseSelection(at index: Int) {
        guard let sprite = nodeLayers[index], !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let pulse = CAShapeLayer()
        let r = radius(index) + Tokens.Metrics.graphSelectionGap / zoom
        pulse.path = CGPath(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r), transform: nil)
        pulse.position = CGPoint(x: sprite.bounds.midX, y: sprite.bounds.midY)
        pulse.fillColor = nil
        pulse.strokeColor = color(Tokens.Palette.accentNS)
        pulse.lineWidth = Tokens.Metrics.graphSelectionWidth / zoom
        pulse.opacity = 0
        sprite.addSublayer(pulse)
        let grow = CABasicAnimation(keyPath: "transform.scale")
        grow.fromValue = 1
        grow.toValue = Tokens.Metrics.graphPulseScale
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.9
        fade.toValue = 0
        let group = CAAnimationGroup()
        group.animations = [grow, fade]
        group.duration = Tokens.Motion.graphPulseDuration
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        CATransaction.begin()
        CATransaction.setCompletionBlock { pulse.removeFromSuperlayer() }
        pulse.add(group, forKey: "pulse")
        CATransaction.commit()
    }

    /// Eases the view so the note sits in the middle of the space left of the detail card.
    func centre(on index: Int) {
        guard index < positions.count, bounds.width > 0 else { return }
        let reserve = Tokens.Metrics.detailCardWidth + Tokens.Metrics.detailCardInset
        let target = SIMD2(Double(-reserve / 2), 0)
        let point = SIMD2(Double(positions[index].x), Double(positions[index].y))
        let newPan = GraphGeometry.pan(centring: point, at: target, zoom: Double(zoom))
        if panBeforeCentring == nil { panBeforeCentring = pan }
        ease(to: CGPoint(x: newPan.x, y: newPan.y))
    }

    /// Closing the note eases back to the view from before, unless the user has moved it since.
    func returnFromCentring() {
        guard let previous = panBeforeCentring else { return }
        panBeforeCentring = nil
        ease(to: previous)
    }

    private func ease(to newPan: CGPoint) {
        let from = world.presentation()?.position ?? world.position
        pan = newPan
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        world.position = CGPoint(x: bounds.midX + pan.x, y: bounds.midY + pan.y)
        CATransaction.commit()
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let move = CASpringAnimation(keyPath: "position")
            move.fromValue = NSValue(point: from)
            move.toValue = NSValue(point: world.position)
            move.damping = 26
            move.stiffness = 220
            move.duration = Tokens.Motion.graphCentreDuration
            world.add(move, forKey: "centre")
        }
        positionHoverCard()
    }

    // MARK: Hover card

    func showHoverCard(_ title: String, at index: Int) {
        hoverCard.show(title, in: self)
        hoverCard.anchor = positions[index]
        hoverCard.anchorRadius = radius(index)
        positionHoverCard()
    }

    func hideHoverCard() {
        hoverCard.hide()
    }

    func positionHoverCard() {
        guard let anchor = hoverCard.anchor else { return }
        let point = viewPoint(anchor)
        hoverCard.place(beside: point, clearance: hoverCard.anchorRadius * zoom + Tokens.Metrics.graphHoverCardOffset, within: bounds)
    }
}
