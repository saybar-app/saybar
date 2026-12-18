#!/usr/bin/env swift
// Draws Saybar's app icon from the large idle mascot: the bubble centred on the scene's dark base with
// two soft blooms behind it, as full-bleed square artwork (macOS applies the rounded-rectangle
// mask itself), at every size a macOS app icon set takes.
//
//   swift scripts/make-app-icon.swift
//
// Reads  Saybar/Resources/Assets.xcassets/mascot-idle-large.imageset/mascot-idle-large.png
// Writes Saybar/Resources/Assets.xcassets/AppIcon.appiconset/

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let catalog = URL(fileURLWithPath: "Saybar/Resources/Assets.xcassets")
let source = catalog.appendingPathComponent("mascot-idle-large.imageset/mascot-idle-large.png")
let output = catalog.appendingPathComponent("AppIcon.appiconset")

// The scene's dark base and two category colours, from the asset catalog.
let base = (0x10, 0x13, 0x1C)
let pink = (0xE2, 0x78, 0x9A)
let purple = (0x8D, 0x7F, 0xE0)
/// The bubble's width as a share of the icon's.
let bubbleWidth = 0.60
/// Pixels fainter than this are leftovers from cutting the bubble out, and would show as specks
/// on a dark background.
let alphaFloor: UInt8 = 96

func colour(_ rgb: (Int, Int, Int), _ alpha: CGFloat) -> CGColor {
    CGColor(srgbRed: CGFloat(rgb.0) / 255, green: CGFloat(rgb.1) / 255, blue: CGFloat(rgb.2) / 255, alpha: alpha)
}

/// The bubble cut out cleanly, cropped to the edges of what's actually opaque.
func loadBubble() -> CGImage {
    guard let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else { fatalError("Can't read \(source.path)") }
    let width = image.width, height = image.height
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
          let data = context.data else { fatalError("No bitmap") }
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
    var minX = width, minY = height, maxX = 0, maxY = 0
    for y in 0..<height {
        for x in 0..<width {
            let i = (y * width + x) * 4
            if pixels[i + 3] < alphaFloor {
                pixels[i] = 0; pixels[i + 1] = 0; pixels[i + 2] = 0; pixels[i + 3] = 0
            } else {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
    }
    guard let cleaned = context.makeImage(),
          let cropped = cleaned.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)) else { fatalError("Empty image") }
    return cropped
}

func render(_ bubble: CGImage, pixels size: Int) -> CGImage {
    let s = CGFloat(size)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fatalError("No context") }
    context.interpolationQuality = .high
    context.setFillColor(colour(base, 1))
    context.fill(CGRect(x: 0, y: 0, width: s, height: s))

    // Soft blooms: a gaussian-like falloff, pink toward the top left, purple toward the bottom
    // right (Core Graphics puts y = 0 at the bottom).
    func bloom(_ rgb: (Int, Int, Int), centre: CGPoint, radius: CGFloat, strength: CGFloat) {
        let stops: [(CGFloat, CGFloat)] = [(0, 1), (0.3, 0.72), (0.55, 0.38), (0.8, 0.12), (1, 0)]
        let gradient = CGGradient(colorsSpace: space, colors: stops.map { colour(rgb, strength * $0.1) } as CFArray, locations: stops.map(\.0))!
        context.drawRadialGradient(gradient, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: radius, options: [])
    }
    bloom(pink, centre: CGPoint(x: s * 0.24, y: s * 0.78), radius: s * 0.62, strength: 0.62)
    bloom(purple, centre: CGPoint(x: s * 0.78, y: s * 0.22), radius: s * 0.62, strength: 0.58)

    let width = s * bubbleWidth
    let height = width * CGFloat(bubble.height) / CGFloat(bubble.width)
    context.draw(bubble, in: CGRect(x: (s - width) / 2, y: (s - height) / 2, width: width, height: height))
    return context.makeImage()!
}

func write(_ image: CGImage, to url: URL) {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { fatalError("Can't write \(url.path)") }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Can't write \(url.path)") }
}

// Every size a macOS app icon set takes: 16, 32, 128, 256 and 512 points at 1x and 2x.
let sizes: [(points: Int, scale: Int)] = [16, 32, 128, 256, 512].flatMap { [($0, 1), ($0, 2)] }
try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let bubble = loadBubble()
var entries: [[String: String]] = []
for (points, scale) in sizes {
    let pixels = points * scale
    let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
    write(render(bubble, pixels: pixels), to: output.appendingPathComponent(name))
    entries.append(["filename": name, "idiom": "mac", "scale": "\(scale)x", "size": "\(points)x\(points)"])
}
let contents: [String: Any] = ["images": entries, "info": ["author": "xcode", "version": 1]]
let json = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try json.write(to: output.appendingPathComponent("Contents.json"))
print("Wrote \(entries.count) icon sizes to \(output.path)")
