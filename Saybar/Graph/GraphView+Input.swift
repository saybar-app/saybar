import AppKit

/// The graph's mouse and keyboard: click a note to open it, a hub to filter to its
/// category, the background to close; drag the background to pan, a note onto another to link
/// them; scroll or pinch to zoom; click a link for Confirm or Remove; Esc closes, 0 fits.
extension GraphView {
    // MARK: Hit testing

    func node(at world: CGPoint, excluding: Int? = nil) -> Int? {
        var best: (index: Int, distance: CGFloat)?
        let slop = Tokens.Metrics.graphHitSlop / zoom
        for index in positions.indices where index != excluding {
            let dx = positions[index].x - world.x
            let dy = positions[index].y - world.y
            let reach = radius(index) + slop
            let distance = dx * dx + dy * dy
            if distance <= reach * reach, distance < (best?.distance ?? .infinity) {
                best = (index, distance)
            }
        }
        return best?.index
    }

    /// A link under the pointer: confirmed links always, suggested ones only while shown.
    func edge(at world: CGPoint) -> Int? {
        let reach = Tokens.Metrics.graphHitSlop / zoom
        for (index, edge) in data.edges.enumerated() where edge.isNoteLink {
            if edge.kind == .suggested, !showsAllSuggestions, focus != edge.a, focus != edge.b { continue }
            if Self.distance(from: world, toSegment: positions[edge.a], positions[edge.b]) <= reach {
                return index
            }
        }
        return nil
    }

    static func distance(from p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let length2 = dx * dx + dy * dy
        guard length2 > 0 else { return hypot(p.x - a.x, p.y - a.y) }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / length2))
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }

    // MARK: Hover

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseMoved(with event: NSEvent) {
        let target = node(at: worldPoint(convert(event.locationInWindow, from: nil)))
        updateHover(target)
        (target == nil ? NSCursor.arrow : NSCursor.pointingHand).set()
    }

    override func mouseExited(with event: NSEvent) {
        updateHover(nil)
        NSCursor.arrow.set()
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        let world = worldPoint(point)
        pressStart = point
        didDrag = false
        if let index = node(at: world) {
            press = data.nodes[index].isCategory ? .hub(index) : .note(index)
        } else if let index = edge(at: world) {
            press = .edge(index)
        } else {
            press = .background(last: point)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if !didDrag, hypot(point.x - pressStart.x, point.y - pressStart.y) < Tokens.Metrics.graphDragThreshold { return }
        didDrag = true
        switch press {
        case .background(let last):
            world.removeAnimation(forKey: "centre")
            panBeforeCentring = nil
            pan.x += point.x - last.x
            pan.y += point.y - last.y
            press = .background(last: point)
            applyTransform()
        case .hub, .edge:
            press = .background(last: point)
        case .note(let source):
            hideHoverCard()
            drawLinkDrag(from: source, to: worldPoint(point))
        case .none:
            break
        }
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        defer {
            press = .none
            clearLinkDrag()
        }
        switch press {
        case .note(let source) where didDrag:
            guard let target = node(at: worldPoint(point), excluding: source),
                  let from = noteID(source), let to = noteID(target) else { return }
            actions?.link(from, to)
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        case .note(let index):
            actions?.selectNote(noteID(index))
        case .hub(let index) where !didDrag:
            if let id = categoryID(index) { actions?.selectCategory(id) }
        case .edge(let index) where !didDrag:
            showMenu(forEdge: index, at: point)
        case .background where !didDrag:
            actions?.selectNote(nil)
        default:
            break
        }
    }

    override func scrollWheel(with event: NSEvent) {
        let sensitivity = event.hasPreciseScrollingDeltas ? Tokens.Metrics.graphScrollZoomPrecise : Tokens.Metrics.graphScrollZoomWheel
        zoom(by: exp(event.scrollingDeltaY * sensitivity), around: convert(event.locationInWindow, from: nil))
    }

    override func magnify(with event: NSEvent) {
        zoom(by: 1 + event.magnification, around: convert(event.locationInWindow, from: nil))
    }

    override func keyDown(with event: NSEvent) {
        switch event.charactersIgnoringModifiers {
        case "0":
            world.removeAnimation(forKey: "centre")
            panBeforeCentring = nil
            fitToView()
        case "\u{1b}":
            actions?.selectNote(nil)
        default:
            super.keyDown(with: event)
        }
    }

    // MARK: Linking and link menu

    func drawLinkDrag(from source: Int, to world: CGPoint) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let line = CGMutablePath()
        line.move(to: positions[source])
        line.addLine(to: world)
        dragLayer.path = line
        let target = node(at: world, excluding: source).flatMap { data.nodes[$0].isCategory ? nil : $0 }
        if let target {
            let r = radius(target) + Tokens.Metrics.graphSelectionGap / zoom
            let p = positions[target]
            dropLayer.path = CGPath(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r), transform: nil)
        } else {
            dropLayer.path = nil
        }
        CATransaction.commit()
        // A light bump as the link snaps onto a note.
        if target != linkSnapTarget, target != nil {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        linkSnapTarget = target
    }

    func clearLinkDrag() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dragLayer.path = nil
        dropLayer.path = nil
        CATransaction.commit()
        linkSnapTarget = nil
    }

    /// Clicking a link offers Confirm (for a suggestion) or Remove.
    func showMenu(forEdge index: Int, at point: CGPoint) {
        let edge = data.edges[index]
        guard let a = noteID(edge.a), let b = noteID(edge.b) else { return }
        menuEdge = (a, b)
        let menu = NSMenu()
        if edge.kind == .suggested {
            let confirm = NSMenuItem(title: Strings.Notes.confirm, action: #selector(confirmMenuEdge), keyEquivalent: "")
            confirm.target = self
            menu.addItem(confirm)
        }
        let remove = NSMenuItem(title: Strings.Notes.remove, action: #selector(removeMenuEdge), keyEquivalent: "")
        remove.target = self
        menu.addItem(remove)
        menu.popUp(positioning: nil, at: point, in: self)
    }

    @objc func confirmMenuEdge() {
        guard let menuEdge else { return }
        actions?.confirmLink(menuEdge.0, menuEdge.1)
    }

    @objc func removeMenuEdge() {
        guard let menuEdge else { return }
        actions?.removeLink(menuEdge.0, menuEdge.1)
    }
}
