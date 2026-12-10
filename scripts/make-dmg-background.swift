// Draws the background of the DMG window and writes Resources/DMG/background.png (1x) and
// background@2x.png; scripts/make-dmg.sh combines them. Usage (from the repository root):
// swift scripts/make-dmg-background.swift
//
// Finder does not adapt DMG backgrounds to the appearance; it keeps dark icon labels on a light
// background, also in dark mode. Finder may show its path and status bars (the person's own
// Finder setting), which cover the bottom 56 points: keep text and icons above them.
// Keep the layout in step with scripts/dmg-settings.py (window size, icon size and positions).

import AppKit

/// Window content size in points (window height minus the 32-point title bar), and the icon
/// centers measured from the top left, as in Finder.
let size = NSSize(width: 560, height: 348)
let iconSize: CGFloat = 88
let appCenter = NSPoint(x: 150, y: 170)
let applicationsCenter = NSPoint(x: 410, y: 170)
let instruction = "Drag Sleep Steward to Applications"

/// Converts a top-left point to the bottom-left coordinates AppKit draws in.
func flip(_ point: NSPoint) -> NSPoint { NSPoint(x: point.x, y: size.height - point.y) }

func color(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

/// The app icon's blues.
let indigo = 0x4561B8 as UInt32
let navy = 0x1A214D as UInt32

func draw() {
    // Light backdrop with a hint of the icon's blue.
    color(0xF5F6FC).setFill()
    NSRect(origin: .zero, size: size).fill()

    // Three chevrons, from faint to strong, between the icons.
    let middle = flip(NSPoint(x: (appCenter.x + applicationsCenter.x) / 2, y: appCenter.y))
    let half: CGFloat = 16, depth: CGFloat = 15, spacing: CGFloat = 25
    for (index, alpha) in [0.25, 0.55, 1.0].enumerated() {
        let x = middle.x + CGFloat(index - 1) * spacing - depth / 2
        let chevron = NSBezierPath()
        chevron.move(to: NSPoint(x: x, y: middle.y + half))
        chevron.line(to: NSPoint(x: x + depth, y: middle.y))
        chevron.line(to: NSPoint(x: x, y: middle.y - half))
        chevron.lineWidth = 4
        chevron.lineCapStyle = .round
        chevron.lineJoinStyle = .round
        color(indigo, alpha: alpha).setStroke()
        chevron.stroke()
    }

    // Instruction, above the icons.
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    let text = NSAttributedString(string: instruction, attributes: [
        .font: NSFont.systemFont(ofSize: 18, weight: .medium),
        .foregroundColor: color(navy),
        .paragraphStyle: style,
    ])
    let height = text.size().height
    text.draw(in: NSRect(x: 0, y: flip(NSPoint(x: 0, y: 72)).y - height / 2,
                         width: size.width, height: height))
}

func render(scale: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size // 72 dpi at 1x, 144 dpi at 2x: Finder needs both to pick the right one.
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let folder = URL(fileURLWithPath: "Resources/DMG", isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
try render(scale: 1).write(to: folder.appendingPathComponent("background.png"))
try render(scale: 2).write(to: folder.appendingPathComponent("background@2x.png"))
print("Wrote Resources/DMG/background.png and background@2x.png")
