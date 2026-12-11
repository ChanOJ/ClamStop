// Gives a window snapshot (scripts/screenshots.sh, 2x) the look of a macOS window capture
// (Shift-Command-5 or Shift-Command-4 then Space): rounded corners, a hairline edge and the window
// shadow on a transparent margin, for pages that cannot style an image (README.md).
//
//   swift scripts/window-frame.swift <snapshot.png> <output.png> light|dark
import AppKit

let args = CommandLine.arguments
guard args.count == 4, let source = NSImage(contentsOfFile: args[1]),
      let input = source.representations.first as? NSBitmapImageRep else {
    FileHandle.standardError.write("usage: window-frame.swift <snapshot.png> <output.png> light|dark\n".data(using: .utf8)!)
    exit(1)
}
let dark = args[3] == "dark"
// Measured on a capture of the settings window (macOS 27, 2x), in pixels; the corner radius on 2026-12-11.
let radius: CGFloat = 32, side: CGFloat = 112, top: CGFloat = 76, bottom: CGFloat = 150
let window = CGSize(width: input.pixelsWide, height: input.pixelsHigh)
let size = CGSize(width: window.width + 2 * side, height: window.height + top + bottom)

let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                        bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let frame = CGRect(origin: CGPoint(x: side, y: bottom), size: window)
let shape = CGPath(roundedRect: frame, cornerWidth: radius, cornerHeight: radius, transform: nil)

// The shadow: a soft one below the window, as macOS draws it for the active window.
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -44), blur: 100,
                  color: NSColor.black.withAlphaComponent(dark ? 0.6 : 0.4).cgColor)
context.addPath(shape)
context.setFillColor(NSColor.black.cgColor)
context.fillPath()
context.restoreGState()

// The window, clipped to its rounded corners.
context.saveGState()
context.addPath(shape)
context.clip()
context.draw(input.cgImage!, in: frame)
context.restoreGState()

// The hairline edge: dark outside, light inside in dark mode.
context.addPath(CGPath(roundedRect: frame.insetBy(dx: -0.5, dy: -0.5), cornerWidth: radius + 0.5,
                       cornerHeight: radius + 0.5, transform: nil))
context.setStrokeColor(NSColor.black.withAlphaComponent(dark ? 0.85 : 0.2).cgColor)
context.setLineWidth(1)
context.strokePath()
if dark {
    context.addPath(CGPath(roundedRect: frame.insetBy(dx: 1.5, dy: 1.5), cornerWidth: radius - 1.5,
                           cornerHeight: radius - 1.5, transform: nil))
    context.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
    context.setLineWidth(1)
    context.strokePath()
}

let output = NSBitmapImageRep(cgImage: context.makeImage()!)
output.size = NSSize(width: size.width / 2, height: size.height / 2)
try! output.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
