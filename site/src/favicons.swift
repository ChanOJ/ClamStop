// Draws the favicons from the app icon: site/favicon.ico (16, 32 and 48 px, for what asks for
// that file) and site/img/icon-96.png (search engines want a multiple of 48 px). macOS only;
// run again after changing the icon:
//   swift site/src/favicons.swift
import AppKit

let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let site = source.deletingLastPathComponent()
let iconFile = site.deletingLastPathComponent().appendingPathComponent("Resources/AppIcon.icns")
guard let icon = NSImage(contentsOf: iconFile) else { fatalError("cannot read \(iconFile.path)") }

func png(_ pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSGraphicsContext.current?.imageInterpolation = .high
    icon.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

extension Data {
    mutating func append<T: FixedWidthInteger>(littleEndian value: T) {
        Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) }
    }
}

// An ICO file: a directory of the images, then the images, which may be PNG files.
let images = [16, 32, 48].map { (size: $0, data: png($0)) }
var ico = Data()
for value: UInt16 in [0, 1, UInt16(images.count)] { ico.append(littleEndian: value) }
var offset = 6 + 16 * images.count
for image in images {
    ico.append(contentsOf: [UInt8(image.size), UInt8(image.size), 0, 0])
    ico.append(littleEndian: UInt16(1))   // color planes
    ico.append(littleEndian: UInt16(32))  // bits per pixel
    ico.append(littleEndian: UInt32(image.data.count))
    ico.append(littleEndian: UInt32(offset))
    offset += image.data.count
}
images.forEach { ico.append($0.data) }

try ico.write(to: site.appendingPathComponent("favicon.ico"))
try png(96).write(to: site.appendingPathComponent("img/icon-96.png"))
print("site/favicon.ico, site/img/icon-96.png")
