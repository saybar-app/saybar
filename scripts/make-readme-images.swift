#!/usr/bin/env swift
// Draws the README's header card and buttons at 2x, in the app's scene and rounded type.
//
//   swift scripts/make-readme-images.swift
//
// Writes.github/readme/header.png, download.png and website.png. The screenshots beside them
// come from the app itself (-SaybarDebugDemoNotes with -SaybarDebugWindowShots, and
// -SaybarDebugPanelShots), so they show the real windows with invented notes.
import AppKit

let output = URL(fileURLWithPath: ".github/readme")
let iconURL = URL(fileURLWithPath: "Saybar/Resources/Assets.xcassets/AppIcon.appiconset/icon_256x256@2x.png")

func colour(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}
let ink = colour(0xF2F3F5)
let marigold = colour(0xFFB84D)
let accentInk = colour(0x1F1400)

func rounded(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
    let base = NSFont.systemFont(ofSize: size, weight: weight)
    return base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
}

/// Renders at 2x into a transparent PNG; drawing uses a top-left origin in points.
func draw(_ name: String, width: CGFloat, height: CGFloat, _ body: (NSSize) -> Void) throws {
    let size = NSSize(width: width, height: height)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * 2), pixelsHigh: Int(height * 2), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    context.cgContext.translateBy(x: 0, y: height)
    context.cgContext.scaleBy(x: 1, y: -1)
    body(size)
    NSGraphicsContext.restoreGraphicsState()
    let converted = rep.converting(to: .sRGB, renderingIntent: .default)!
    converted.size = size
    try converted.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name))
    print("Wrote \(name)")
}

/// Text drawn in a flipped context: `point` is the top-left of the line box.
func text(_ string: NSAttributedString, at point: NSPoint) {
    NSGraphicsContext.saveGraphicsState()
    let cg = NSGraphicsContext.current!.cgContext
    let lineHeight = string.size().height
    cg.translateBy(x: point.x, y: point.y + lineHeight)
    cg.scaleBy(x: 1, y: -1)
    string.draw(at: .zero)
    NSGraphicsContext.restoreGraphicsState()
}

func bloom(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ c: NSColor, _ strength: CGFloat) {
    NSGradient(colors: [c.withAlphaComponent(strength), c.withAlphaComponent(strength * 0.4), c.withAlphaComponent(0)],
               atLocations: [0, 0.45, 1], colorSpace: .sRGB)!
        .draw(fromCenter: NSPoint(x: x, y: y), radius: 0, toCenter: NSPoint(x: x, y: y), radius: radius, options: [])
}

func chip(_ label: String, at origin: NSPoint, dot: NSColor?) -> CGFloat {
    let string = NSAttributedString(string: label, attributes: [.font: rounded(14, .semibold), .foregroundColor: ink.withAlphaComponent(0.9)])
    let padding: CGFloat = 12
    let dotSpace: CGFloat = dot == nil ? 0 : 15
    let width = string.size().width + padding * 2 + dotSpace
    let rect = NSRect(x: origin.x, y: origin.y, width: width, height: 30)
    ink.withAlphaComponent(0.08).setFill()
    NSBezierPath(roundedRect: rect, xRadius: 15, yRadius: 15).fill()
    ink.withAlphaComponent(0.1).setStroke()
    let edge = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 14.5, yRadius: 14.5)
    edge.lineWidth = 1
    edge.stroke()
    if let dot {
        NSGraphicsContext.saveGraphicsState()
        let glow = NSShadow()
        glow.shadowColor = dot
        glow.shadowBlurRadius = 6
        glow.set()
        dot.setFill()
        NSBezierPath(ovalIn: NSRect(x: rect.minX + padding, y: rect.midY - 3.5, width: 7, height: 7)).fill()
        NSGraphicsContext.restoreGraphicsState()
    }
    text(string, at: NSPoint(x: rect.minX + padding + dotSpace, y: rect.midY - string.size().height / 2))
    return width
}

try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

// The header: the app's dark scene with blooms, the icon, the line and what it is.
try draw("header.png", width: 880, height: 360) { size in
    let card = NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: 28, yRadius: 28)
    card.addClip()
    colour(0x10131C).setFill()
    NSRect(origin: .zero, size: size).fill()
    bloom(90, 20, 420, colour(0xED90AD), 0.34)
    bloom(860, 380, 460, colour(0xA598EC), 0.36)
    bloom(900, 120, 240, marigold, 0.14)
    bloom(40, 380, 300, colour(0x74B1E8), 0.14)

    let icon = NSImage(contentsOf: iconURL)!
    let iconRect = NSRect(x: 64, y: 92, width: 176, height: 176)
    bloom(iconRect.midX, iconRect.midY, 170, marigold, 0.2)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.5)
    shadow.shadowBlurRadius = 30
    shadow.shadowOffset = NSSize(width: 0, height: 14)
    shadow.set()
    // The canvas is flipped for text; turn the icon the right way up about its own centre.
    let cg = NSGraphicsContext.current!.cgContext
    cg.translateBy(x: 0, y: iconRect.minY + iconRect.maxY)
    cg.scaleBy(x: 1, y: -1)
    NSBezierPath(roundedRect: iconRect, xRadius: 40, yRadius: 40).addClip()
    icon.draw(in: iconRect)
    NSGraphicsContext.restoreGraphicsState()

    let display = rounded(60, .heavy)
    text(NSAttributedString(string: "Say it.", attributes: [.font: display, .foregroundColor: ink, .kern: -2.2]), at: NSPoint(x: 286, y: 58))
    let second = NSMutableAttributedString(string: "It's sorted", attributes: [.font: display, .foregroundColor: ink.withAlphaComponent(0.86), .kern: -2.2])
    second.append(NSAttributedString(string: ".", attributes: [.font: display, .foregroundColor: marigold]))
    text(second, at: NSPoint(x: 286, y: 118))
    let tagline = [.font: rounded(19, .medium), .foregroundColor: ink.withAlphaComponent(0.72)] as [NSAttributedString.Key: Any]
    text(NSAttributedString(string: "Voice notes from your Mac's menu bar,", attributes: tagline), at: NSPoint(x: 289, y: 196))
    text(NSAttributedString(string: "sorted and linked on device.", attributes: tagline), at: NSPoint(x: 289, y: 222))
    var x: CGFloat = 288
    x += chip("Free and open source", at: NSPoint(x: x, y: 270), dot: marigold) + 8
    x += chip("macOS 26 or later", at: NSPoint(x: x, y: 270), dot: nil) + 8
    _ = chip("Apple Silicon", at: NSPoint(x: x, y: 270), dot: nil)
}

// Buttons: marigold for the download, dark glass for the website. Both read on light and dark GitHub.
func button(_ name: String, label: String, fill: NSColor, foreground: NSColor, glyph: (NSRect, NSColor) -> Void) throws {
    let font = rounded(18, .bold)
    let string = NSAttributedString(string: label, attributes: [.font: font, .foregroundColor: foreground])
    let width = ceil(string.size().width) + 26 + 28 + 24
    try draw(name, width: width, height: 52) { size in
        let shape = NSBezierPath(roundedRect: NSRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1), xRadius: 25, yRadius: 25)
        fill.setFill()
        shape.fill()
        NSColor.white.withAlphaComponent(0.12).setStroke()
        shape.lineWidth = 1
        shape.stroke()
        glyph(NSRect(x: 24, y: 16, width: 20, height: 20), foreground)
        text(string, at: NSPoint(x: 52, y: size.height / 2 - string.size().height / 2))
    }
}

try button("download.png", label: "Download for Mac", fill: marigold, foreground: accentInk) { rect, c in
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: rect.midX, y: rect.minY + 1))
    arrow.line(to: NSPoint(x: rect.midX, y: rect.minY + 13))
    arrow.move(to: NSPoint(x: rect.midX - 5, y: rect.minY + 8))
    arrow.line(to: NSPoint(x: rect.midX, y: rect.minY + 13))
    arrow.line(to: NSPoint(x: rect.midX + 5, y: rect.minY + 8))
    arrow.move(to: NSPoint(x: rect.minX + 3, y: rect.maxY - 2))
    arrow.line(to: NSPoint(x: rect.maxX - 3, y: rect.maxY - 2))
    arrow.lineWidth = 2.2
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    c.setStroke()
    arrow.stroke()
}

try button("website.png", label: "saybar.app", fill: colour(0x1B1F2B), foreground: ink) { rect, c in
    // The menu-bar bubble, outlined, as on the site.
    let scale = rect.width / 18
    let bubble = NSBezierPath()
    func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: rect.minX + x * scale, y: rect.minY + y * scale) }
    bubble.move(to: p(6.5, 3))
    bubble.line(to: p(11.5, 3))
    bubble.appendArc(withCenter: p(11.5, 8), radius: 5 * scale, startAngle: -90, endAngle: 90, clockwise: false)
    bubble.line(to: p(8.4, 13))
    bubble.line(to: p(3.7, 15.7))
    bubble.line(to: p(4.6, 12.62))
    bubble.appendArc(withCenter: p(6.5, 8), radius: 5 * scale, startAngle: 112, endAngle: 270, clockwise: false)
    bubble.close()
    bubble.lineWidth = 1.5
    bubble.lineJoinStyle = .round
    marigold.setStroke()
    bubble.stroke()
    marigold.setFill()
    NSBezierPath(ovalIn: NSRect(x: p(6.7, 7.9).x - 0.8 * scale, y: p(6.7, 7.9).y - 1.15 * scale, width: 1.6 * scale, height: 2.3 * scale)).fill()
    NSBezierPath(ovalIn: NSRect(x: p(11.3, 7.9).x - 0.8 * scale, y: p(11.3, 7.9).y - 1.15 * scale, width: 1.6 * scale, height: 2.3 * scale)).fill()
}
