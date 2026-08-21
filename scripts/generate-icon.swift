#!/usr/bin/env swift
// Dev-time asset generator — regenerates Resources/AppIcon.icns from vector drawing
// code (no external design tool / SVG dependency). Not part of the app or build.sh;
// run by hand only when the icon design itself changes.
//
//   swift scripts/generate-icon.swift
//
import AppKit

let canvas: CGFloat = 1024

func drawIcon(size: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(size), pixelsHigh: Int(size),
        bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let scale = size / canvas
    ctx.scaleBy(x: scale, y: scale)

    // Background: rounded-square (squircle-ish), near-black charcoal with a subtle
    // vertical gradient for depth.
    let inset: CGFloat = 52
    let bgRect = CGRect(x: inset, y: inset, width: canvas - inset * 2, height: canvas - inset * 2)
    let bgPath = CGPath(roundedRect: bgRect, cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.addPath(bgPath)
    ctx.clip()
    let bgColors = [
        CGColor(red: 0.106, green: 0.114, blue: 0.137, alpha: 1), // #1B1D23
        CGColor(red: 0.055, green: 0.059, blue: 0.071, alpha: 1), // #0E0F12
    ] as CFArray
    let bgGradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: bgColors, locations: [0, 1])!
    ctx.drawLinearGradient(
        bgGradient,
        start: CGPoint(x: canvas / 2, y: canvas - inset),
        end: CGPoint(x: canvas / 2, y: inset),
        options: []
    )
    ctx.resetClip()

    // Eye glyph: an almond/lens shape (open eye — vigilance, staying awake), amber/gold.
    let cx: CGFloat = 512, cy: CGFloat = 512
    let halfWidth: CGFloat = 280
    let topBulge: CGFloat = 150
    let bottomBulge: CGFloat = 100

    let eyePath = CGMutablePath()
    let leftTip = CGPoint(x: cx - halfWidth, y: cy)
    let rightTip = CGPoint(x: cx + halfWidth, y: cy)
    eyePath.move(to: leftTip)
    eyePath.addCurve(
        to: rightTip,
        control1: CGPoint(x: cx - halfWidth * 0.38, y: cy - topBulge),
        control2: CGPoint(x: cx + halfWidth * 0.38, y: cy - topBulge)
    )
    eyePath.addCurve(
        to: leftTip,
        control1: CGPoint(x: cx + halfWidth * 0.38, y: cy + bottomBulge),
        control2: CGPoint(x: cx - halfWidth * 0.38, y: cy + bottomBulge)
    )
    eyePath.closeSubpath()

    ctx.saveGState()
    ctx.addPath(eyePath)
    ctx.clip()
    let eyeColors = [
        CGColor(red: 0.965, green: 0.694, blue: 0.318, alpha: 1), // #F6B151
        CGColor(red: 0.867, green: 0.529, blue: 0.157, alpha: 1), // #DD8728
    ] as CFArray
    let eyeGradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: eyeColors, locations: [0, 1])!
    ctx.drawLinearGradient(
        eyeGradient,
        start: CGPoint(x: cx, y: cy + topBulge),
        end: CGPoint(x: cx, y: cy - bottomBulge),
        options: []
    )
    ctx.restoreGState()

    // Pupil: cuts back to the background colour so the eye reads as open, not a solid disc.
    let pupilRadius: CGFloat = 112
    ctx.setFillColor(CGColor(red: 0.055, green: 0.059, blue: 0.071, alpha: 1))
    ctx.fillEllipse(in: CGRect(x: cx - pupilRadius, y: cy - pupilRadius, width: pupilRadius * 2, height: pupilRadius * 2))

    // Highlight dot for a touch of life.
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.85))
    let hl: CGFloat = 26
    ctx.fillEllipse(in: CGRect(x: cx - 46, y: cy + 24, width: hl, height: hl))

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let sizes: [CGFloat] = [16, 32, 64, 128, 256, 512, 1024]
let iconsetURL = URL(fileURLWithPath: "Resources/AppIcon.iconset")
try? FileManager.default.removeItem(at: iconsetURL)
try! FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

// (design pixel size, filename)
let entries: [(CGFloat, String)] = [
    (16, "icon_16x16.png"), (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"), (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"), (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"), (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"), (1024, "icon_512x512@2x.png"),
]

for (size, filename) in entries {
    let rep = drawIcon(size: size)
    let png = rep.representation(using: .png, properties: [:])!
    try! png.write(to: iconsetURL.appendingPathComponent(filename))
    print("wrote \(filename) (\(Int(size))px)")
}

print("==> iconutil -c icns")
let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconsetURL.path, "-o", "Resources/AppIcon.icns"]
try! task.run()
task.waitUntilExit()
try? FileManager.default.removeItem(at: iconsetURL)
print(task.terminationStatus == 0 ? "==> wrote Resources/AppIcon.icns" : "==> iconutil failed")
