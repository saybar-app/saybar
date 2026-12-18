import AppKit

/// The graph's glows, drawn once per colour and shared by every node. Cleared when the appearance changes.
final class GraphSprites {
    private var notes: [Int: CGImage] = [:]
    private var hubs: [Int: CGImage] = [:]
    private var spark: CGImage?

    func reset() {
        notes = [:]
        hubs = [:]
        spark = nil
    }

    /// A 6-point dot with a faint glow. `key` names the colour (a category slot, or Inbox).
    func note(_ key: Int, color: CGColor) -> CGImage? {
        if let cached = notes[key] { return cached }
        let image = Self.dot(color: color, core: Tokens.Metrics.graphNoteDiameter, glowScale: Tokens.Metrics.graphNoteGlowScale,
                             glowAlpha: Tokens.Metrics.graphNoteGlowAlpha, scale: Tokens.Metrics.graphNoteSpriteScale)
        notes[key] = image
        return image
    }

    /// An orb at the largest hub size; smaller hubs show it scaled down.
    func hub(_ key: Int, color: CGColor) -> CGImage? {
        if let cached = hubs[key] { return cached }
        let image = Self.orb(color: color, core: Tokens.Metrics.graphHubMaxDiameter, bloomScale: Tokens.Metrics.graphHubBloomScale,
                             bloomAlpha: Tokens.Metrics.graphHubBloomAlpha, scale: Tokens.Metrics.graphHubSpriteScale)
        hubs[key] = image
        return image
    }

    /// The bright spark that carries a new note to its place.
    func spark(color: CGColor) -> CGImage? {
        if let spark { return spark }
        spark = Self.dot(color: color, core: Tokens.Metrics.graphSparkDiameter, glowScale: Tokens.Metrics.graphNoteGlowScale,
                         glowAlpha: 0.8, scale: Tokens.Metrics.graphNoteSpriteScale)
        return spark
    }

    // MARK: Drawing

    private static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    private static func canvas(side: Int) -> CGContext? {
        CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    private static func dot(color: CGColor, core: CGFloat, glowScale: CGFloat, glowAlpha: CGFloat, scale: CGFloat) -> CGImage? {
        let side = Int((core * glowScale * scale).rounded(.up))
        guard let context = canvas(side: side) else { return nil }
        let centre = CGPoint(x: CGFloat(side) / 2, y: CGFloat(side) / 2)
        let radius = core * scale / 2
        let alpha = color.alpha
        if let glow = CGGradient(colorsSpace: space, colors: [color.copy(alpha: glowAlpha * alpha)!, color.copy(alpha: 0)!] as CFArray, locations: [0, 1]) {
            context.drawRadialGradient(glow, startCenter: centre, startRadius: radius, endCenter: centre, endRadius: CGFloat(side) / 2, options: [])
        }
        context.setFillColor(color)
        context.fillEllipse(in: CGRect(x: centre.x - radius, y: centre.y - radius, width: 2 * radius, height: 2 * radius))
        return context.makeImage()
    }

    /// A lit sphere (a highlight up and to the left, darker at the rim) inside a soft bloom.
    private static func orb(color: CGColor, core: CGFloat, bloomScale: CGFloat, bloomAlpha: CGFloat, scale: CGFloat) -> CGImage? {
        let side = Int((core * bloomScale * scale).rounded(.up))
        guard let context = canvas(side: side) else { return nil }
        let centre = CGPoint(x: CGFloat(side) / 2, y: CGFloat(side) / 2)
        let radius = core * scale / 2
        if let bloom = CGGradient(colorsSpace: space, colors: [color.copy(alpha: bloomAlpha)!, color.copy(alpha: 0)!] as CFArray, locations: [0, 1]) {
            context.drawRadialGradient(bloom, startCenter: centre, startRadius: radius * 0.8, endCenter: centre, endRadius: CGFloat(side) / 2, options: [])
        }
        let rim = CGRect(x: centre.x - radius, y: centre.y - radius, width: 2 * radius, height: 2 * radius)
        context.saveGState()
        context.addEllipse(in: rim)
        context.clip()
        let light = mix(color, toward: 1, by: 0.45)
        let dark = mix(color, toward: 0, by: 0.15)
        if let body = CGGradient(colorsSpace: space, colors: [light, color, dark] as CFArray, locations: [0, 0.55, 1]) {
            let highlight = CGPoint(x: centre.x - radius * 0.35, y: centre.y + radius * 0.35)
            context.drawRadialGradient(body, startCenter: highlight, startRadius: 0, endCenter: centre, endRadius: radius, options: [.drawsAfterEndLocation])
        }
        context.restoreGState()
        return context.makeImage()
    }

    /// Mixes a colour toward white (1) or black (0).
    private static func mix(_ color: CGColor, toward value: CGFloat, by fraction: CGFloat) -> CGColor {
        guard let rgb = color.converted(to: space, intent: .defaultIntent, options: nil)?.components, rgb.count >= 3 else { return color }
        let mixed = rgb.prefix(3).map { $0 + (value - $0) * fraction }
        return CGColor(colorSpace: space, components: mixed + [rgb.count > 3 ? rgb[3] : 1]) ?? color
    }
}
