import AppKit
import CoreGraphics
import Foundation

// Generates the Audiamp iOS app icon from a scalable design.
// Run on macOS: swift scripts/generate_app_icon.swift
let size = 1024
let destination = "Audiamp/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: size, pixelsHigh: size,
    bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0, bitsPerPixel: 0
)!
let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = graphics
let ctx = graphics.cgContext
let bounds = CGRect(x: 0, y: 0, width: size, height: size)

func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: CGColorSpaceCreateDeviceRGB(), components: [red, green, blue, alpha])!
}

// Full-bleed opaque background: iOS rounds icon corners itself.
let background = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
    colors: [color(0.09, 0.10, 0.13), color(0.015, 0.018, 0.026)] as CFArray,
    locations: [0, 1])!
ctx.drawLinearGradient(background, start: CGPoint(x: 100, y: 1024),
    end: CGPoint(x: 900, y: 0), options: [])

// Dark circular surface behind the play triangle.
let disc = CGRect(x: 135, y: 135, width: 754, height: 754)
ctx.setFillColor(color(0.025, 0.029, 0.040))
ctx.fillEllipse(in: disc)

// Soft luminous ring, with multiple low-opacity strokes.
let ring = CGRect(x: 142, y: 142, width: 740, height: 740)
for (width, alpha) in [(24.0, 0.025), (14.0, 0.055), (7.0, 0.15), (3.5, 0.66)] {
    ctx.setStrokeColor(color(0.75, 0.84, 1.0, CGFloat(alpha)))
    ctx.setLineWidth(CGFloat(width))
    ctx.strokeEllipse(in: ring)
}
let lightRing = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
    colors: [color(0.95, 0.97, 1.0, 0.9), color(0.50, 0.63, 0.85, 0.32)] as CFArray,
    locations: [0, 1])!
ctx.saveGState()
ctx.addEllipse(in: ring.insetBy(dx: -2, dy: -2))
ctx.addEllipse(in: ring.insetBy(dx: 2, dy: 2))
ctx.clip(using: .evenOdd)
ctx.drawLinearGradient(lightRing, start: CGPoint(x: 450, y: 950),
    end: CGPoint(x: 600, y: 100), options: [])
ctx.restoreGState()

// Rounded white play glyph, visually centered.
let play = CGMutablePath()
play.move(to: CGPoint(x: 393, y: 349))
play.addQuadCurve(to: CGPoint(x: 426, y: 332), control: CGPoint(x: 393, y: 329))
play.addLine(to: CGPoint(x: 686, y: 486))
play.addQuadCurve(to: CGPoint(x: 686, y: 536), control: CGPoint(x: 730, y: 511))
play.addLine(to: CGPoint(x: 426, y: 691))
play.addQuadCurve(to: CGPoint(x: 393, y: 673), control: CGPoint(x: 393, y: 694))
play.closeSubpath()
ctx.addPath(play)
ctx.setFillColor(color(0.985, 0.988, 1.0))
ctx.fillPath()

ctx.flush()
NSGraphicsContext.restoreGraphicsState()
try FileManager.default.createDirectory(
    atPath: (destination as NSString).deletingLastPathComponent,
    withIntermediateDirectories: true
)
guard let png = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("Unable to encode Audiamp app icon")
}
try png.write(to: URL(fileURLWithPath: destination))
print("Generated \(destination)")
