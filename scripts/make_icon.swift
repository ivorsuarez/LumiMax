// Draws the LumiMax app icon (1024x1024 PNG) with CoreGraphics.
// Usage: swift scripts/make_icon.swift Resources/icon-1024.png
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources/icon-1024.png"
let size = 1024
let s = CGFloat(size)
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
    space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
)!

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: cs, components: [r, g, b, a])!
}

// Rounded square body (macOS icon grid).
let inset: CGFloat = 86
let body = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
let bodyPath = CGPath(roundedRect: body, cornerWidth: 190, cornerHeight: 190, transform: nil)
ctx.addPath(bodyPath)
ctx.clip()

// Background gradient.
let bg = CGGradient(colorsSpace: cs, colors: [
    color(0.035, 0.055, 0.19),
    color(0.07, 0.13, 0.40),
    color(0.10, 0.18, 0.50)
] as CFArray, locations: [0, 0.55, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])

let center = CGPoint(x: s / 2, y: s / 2 - 6)

// Warm halo behind the sun.
let halo = CGGradient(colorsSpace: cs, colors: [
    color(1.0, 0.62, 0.16, 0.90),
    color(1.0, 0.50, 0.10, 0.35),
    color(1.0, 0.45, 0.08, 0.0)
] as CFArray, locations: [0, 0.45, 1])!
ctx.drawRadialGradient(halo, startCenter: center, startRadius: 60, endCenter: center, endRadius: 470, options: [])

// Rays.
ctx.setLineCap(.round)
for i in 0..<12 {
    let angle = CGFloat(i) * .pi / 6 + .pi / 12
    let isLong = i % 2 == 0
    let r0: CGFloat = 248
    let r1: CGFloat = r0 + (isLong ? 205 : 145)
    let p0 = CGPoint(x: center.x + cos(angle) * r0, y: center.y + sin(angle) * r0)
    let p1 = CGPoint(x: center.x + cos(angle) * r1, y: center.y + sin(angle) * r1)
    ctx.setStrokeColor(color(1.0, 0.79, 0.34, isLong ? 0.98 : 0.85))
    ctx.setLineWidth(isLong ? 40 : 32)
    ctx.move(to: p0)
    ctx.addLine(to: p1)
    ctx.strokePath()
}

// Sun disc.
let sunRadius: CGFloat = 196
let sunRect = CGRect(x: center.x - sunRadius, y: center.y - sunRadius, width: sunRadius * 2, height: sunRadius * 2)
ctx.saveGState()
ctx.addEllipse(in: sunRect)
ctx.clip()
let sun = CGGradient(colorsSpace: cs, colors: [
    color(1.0, 1.0, 0.93),
    color(1.0, 0.93, 0.62),
    color(1.0, 0.68, 0.20),
    color(0.98, 0.48, 0.10)
] as CFArray, locations: [0, 0.35, 0.75, 1])!
ctx.drawRadialGradient(
    sun,
    startCenter: CGPoint(x: center.x - 45, y: center.y + 55), startRadius: 8,
    endCenter: center, endRadius: sunRadius * 1.20,
    options: [.drawsAfterEndLocation]
)
ctx.restoreGState()

// Soft specular highlight on the upper-left of the disc.
let highlight = CGGradient(colorsSpace: cs, colors: [
    color(1, 1, 1, 0.55),
    color(1, 1, 1, 0.0)
] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(
    highlight,
    startCenter: CGPoint(x: center.x - 70, y: center.y + 80), startRadius: 4,
    endCenter: CGPoint(x: center.x - 70, y: center.y + 80), endRadius: 120,
    options: []
)

// Subtle bottom edge light.
let edge = CGGradient(colorsSpace: cs, colors: [
    color(1, 0.6, 0.2, 0.0),
    color(1, 0.6, 0.2, 0.28)
] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(
    edge,
    start: CGPoint(x: s / 2, y: inset + 40), end: CGPoint(x: s / 2, y: inset),
    options: []
)

ctx.resetClip()

// Thin inner border for a polished edge.
ctx.addPath(bodyPath)
ctx.setStrokeColor(color(1, 1, 1, 0.18))
ctx.setLineWidth(6)
ctx.strokePath()

guard let image = ctx.makeImage() else {
    fputs("No se pudo crear la imagen\n", stderr)
    exit(1)
}
let url = URL(fileURLWithPath: outPath)
guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    fputs("No se pudo crear el destino\n", stderr)
    exit(1)
}
CGImageDestinationAddImage(dest, image, nil)
guard CGImageDestinationFinalize(dest) else {
    fputs("No se pudo guardar el PNG\n", stderr)
    exit(1)
}
print("Icono escrito en \(outPath)")
