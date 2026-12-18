#!/usr/bin/env swift
// Draws the background of the release disk image's window at 1x and 2x.
//
//   swift scripts/make-dmg-background.swift
//
// Writes Support/DiskImage/background.png (660 by 420) and background@2x.png (1320 by 840);
// scripts/release.sh joins them into one HiDPI TIFF. The window size and icon positions here
// must match DMG_* in scripts/release.sh.
import AppKit

let size = NSSize(width: 660, height: 420)
// Top-left origin, as Finder positions icons. Everything sits high enough that the pill stays
// clear of the bottom when Finder's tab bar (View > Show Tab Bar) takes 36 points off the window.
let appCentre = NSPoint(x: 170, y: 150)
let applicationsCentre = NSPoint(x: 490, y: 150)
// Finder draws a 13-point label with its capitals centred 83.5 points below a 128-point icon's centre
// (measured on macOS 26); each plate is centred there.
let labelCentreBelowIcon: CGFloat = 83.5
let iconSize: CGFloat = 128
let output = URL(fileURLWithPath: "Support/DiskImage")

// Colours from the design tokens (dark scene).
func colour(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}
let sceneBase = colour(0x10131C)
let ink = colour(0xF2F3F5)
let marigold = colour(0xFFB84D)
// Finder draws icon labels black in Light mode and white in Dark mode, whatever the picture.
// This slate has a relative luminance of about 0.18, which gives roughly 4.5:1 against both.
let labelPlate = colour(0x6F7591)

/// Converts a top-left-origin point to AppKit's bottom-left origin.
func flip(_ point: NSPoint) -> NSPoint { NSPoint(x: point.x, y: size.height - point.y) }

func bloom(at centre: NSPoint, radius: CGFloat, _ colour: NSColor, strength: CGFloat) {
    let gradient = NSGradient(colors: [colour.withAlphaComponent(strength), colour.withAlphaComponent(strength * 0.45),
                                       colour.withAlphaComponent(0)], atLocations: [0, 0.45, 1], colorSpace: .sRGB)!
    gradient.draw(fromCenter: flip(centre), radius: 0, toCenter: flip(centre), radius: radius, options: [])
}

func roundedFont(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
    let base = NSFont.systemFont(ofSize: size, weight: weight)
    guard let rounded = base.fontDescriptor.withDesign(.rounded) else { return base }
    return NSFont(descriptor: rounded, size: size) ?? base
}

func withGlow(_ colour: NSColor, blur: CGFloat, _ draw: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = colour
    shadow.shadowBlurRadius = blur
    shadow.shadowOffset = .zero
    shadow.set()
    draw()
    NSGraphicsContext.restoreGraphicsState()
}

/// A point along a cubic curve and the curve's direction there.
func cubic(_ p0: NSPoint, _ p1: NSPoint, _ p2: NSPoint, _ p3: NSPoint, _ t: CGFloat) -> (NSPoint, CGFloat) {
    let u = 1 - t
    let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
    let point = NSPoint(x: a * p0.x + b * p1.x + c * p2.x + d * p3.x, y: a * p0.y + b * p1.y + c * p2.y + d * p3.y)
    let dx = 3 * u * u * (p1.x - p0.x) + 6 * u * t * (p2.x - p1.x) + 3 * t * t * (p3.x - p2.x)
    let dy = 3 * u * u * (p1.y - p0.y) + 6 * u * t * (p2.y - p1.y) + 3 * t * t * (p3.y - p2.y)
    return (point, atan2(dy, dx))
}

func drawBackground() {
    sceneBase.setFill()
    NSRect(origin: .zero, size: size).fill()

    // Soft blooms, as in the app's scene: pink top left, purple bottom right, a little marigold
    // at the right edge and a faint blue at the bottom left.
    bloom(at: NSPoint(x: 70, y: 40), radius: 300, colour(0xED90AD), strength: 0.30)
    bloom(at: NSPoint(x: 620, y: 410), radius: 320, colour(0xA598EC), strength: 0.32)
    bloom(at: NSPoint(x: 680, y: 150), radius: 170, marigold, strength: 0.14)
    bloom(at: NSPoint(x: 20, y: 420), radius: 220, colour(0x74B1E8), strength: 0.12)

    // Name plates under the two icons, wide enough for "Applications" or "Saybar.app".
    for centre in [appCentre, applicationsCentre] {
        let plate = NSRect(x: centre.x - 54, y: centre.y + labelCentreBelowIcon - 13, width: 108, height: 26)
        labelPlate.setFill()
        NSBezierPath(roundedRect: NSRect(origin: flip(NSPoint(x: plate.minX, y: plate.maxY)), size: plate.size),
                     xRadius: 13, yRadius: 13).fill()
    }

    // A gentle upward arc of marigold dots from the app to Applications, small to large,
    // ending in an arrowhead.
    // It rises from the app and levels out, so the arrowhead points at Applications.
    let start = NSPoint(x: appCentre.x + iconSize / 2 + 20, y: appCentre.y + 10)
    let rise1 = NSPoint(x: start.x + 34, y: appCentre.y - 66)
    let tip = NSPoint(x: applicationsCentre.x - iconSize / 2 - 18, y: applicationsCentre.y - 8)
    let rise2 = NSPoint(x: tip.x - 64, y: tip.y - 12)
    let dots = 10
    withGlow(marigold.withAlphaComponent(0.55), blur: 6) {
        marigold.setFill()
        for index in 0..<dots {
            let t = CGFloat(index) / CGFloat(dots) * 0.93
            let radius = 1.3 + CGFloat(index) / CGFloat(dots - 1) * 2.7
            let (point, _) = cubic(start, rise1, rise2, tip, t)
            let p = flip(point)
            NSBezierPath(ovalIn: NSRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)).fill()
        }
        let (_, angle) = cubic(start, rise1, rise2, tip, 1)
        let arrow = NSBezierPath()
        let length: CGFloat = 10
        let spread: CGFloat = .pi / 4.5
        for side in [-1.0, 1.0] {
            let back = NSPoint(x: tip.x - length * cos(angle + side * spread), y: tip.y - length * sin(angle + side * spread))
            arrow.move(to: flip(back))
            arrow.line(to: flip(tip))
        }
        arrow.lineWidth = 3.4
        arrow.lineCapStyle = .round
        arrow.lineJoinStyle = .round
        marigold.setStroke()
        arrow.stroke()
    }

    // The capture pill at the bottom: waveform dots and the instruction.
    let text = NSAttributedString(string: "Drag Saybar to Applications",
                                  attributes: [.font: roundedFont(15, .semibold), .foregroundColor: ink])
    let textSize = text.size()
    let bars: [CGFloat] = [5, 10, 16, 10, 5]
    let barWidth: CGFloat = 4, barGap: CGFloat = 4
    let waveWidth = CGFloat(bars.count) * barWidth + CGFloat(bars.count - 1) * barGap
    let pillHeight: CGFloat = 44
    let pillWidth = 20 + waveWidth + 12 + textSize.width + 22
    let pillCentre = NSPoint(x: size.width / 2, y: 322)
    let pillOrigin = NSPoint(x: pillCentre.x - pillWidth / 2, y: pillCentre.y + pillHeight / 2)
    let pillRect = NSRect(origin: flip(pillOrigin), size: NSSize(width: pillWidth, height: pillHeight))
    let pill = NSBezierPath(roundedRect: pillRect, xRadius: pillHeight / 2, yRadius: pillHeight / 2)

    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowBlurRadius = 18
    shadow.shadowOffset = NSSize(width: 0, height: -6)
    shadow.set()
    colour(0x1B1F2B, 0.88).setFill()
    pill.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: NSColor.white.withAlphaComponent(0.10), ending: NSColor.white.withAlphaComponent(0.02))!
        .draw(in: pill, angle: -90)
    NSColor.white.withAlphaComponent(0.14).setStroke()
    let edge = NSBezierPath(roundedRect: pillRect.insetBy(dx: 0.5, dy: 0.5), xRadius: pillHeight / 2 - 0.5, yRadius: pillHeight / 2 - 0.5)
    edge.lineWidth = 1
    edge.stroke()

    withGlow(marigold.withAlphaComponent(0.6), blur: 5) {
        marigold.setFill()
        var x = pillRect.minX + 20
        for height in bars {
            NSBezierPath(roundedRect: NSRect(x: x, y: pillRect.midY - height / 2, width: barWidth, height: height),
                         xRadius: barWidth / 2, yRadius: barWidth / 2).fill()
            x += barWidth + barGap
        }
    }
    text.draw(at: NSPoint(x: pillRect.minX + 20 + waveWidth + 12, y: pillRect.midY - textSize.height / 2))
}

func render(scale: Int, to name: String) throws {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size   // 72 dpi at 1x, 144 dpi at 2x, so both are the same size in points
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    drawBackground()
    NSGraphicsContext.restoreGraphicsState()
    let converted = rep.converting(to: .sRGB, renderingIntent: .default)!
    converted.size = size   // the conversion forgets the point size
    try converted.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name))
    print("Wrote \(output.appendingPathComponent(name).path) (\(rep.pixelsWide)×\(rep.pixelsHigh))")
}

try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
try render(scale: 1, to: "background.png")
try render(scale: 2, to: "background@2x.png")
