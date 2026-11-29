// Puts each window image (scripts/screenshots.sh) on a plain 2880 x 1800 background without
// transparency, a size the Mac App Store accepts (docs/app-store-edition.md).
// Usage: swift scripts/appstore-frames.swift <output folder> <window.png>...

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let width = 2880, height = 1800
let arguments = Array(CommandLine.arguments.dropFirst())
func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}
guard arguments.count >= 2 else { fail("usage: appstore-frames.swift <output folder> <window.png>...") }
let folder = URL(fileURLWithPath: arguments[0], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

let space = CGColorSpace(name: CGColorSpace.sRGB)!
for path in arguments.dropFirst() {
    let input = URL(fileURLWithPath: path)
    guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
          let window = CGImageSourceCreateImageAtIndex(source, 0, nil) else { fail("cannot read \(path)") }
    guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { fail("cannot create the canvas") }
    // The colors of the app icon.
    let colors = [CGColor(srgbRed: 0.29, green: 0.37, blue: 0.69, alpha: 1),
                  CGColor(srgbRed: 0.11, green: 0.13, blue: 0.30, alpha: 1)]
    context.drawLinearGradient(CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!,
                               start: CGPoint(x: 0, y: height), end: CGPoint(x: 0, y: 0), options: [])
    // As large as fits with a margin, enlarged at most 1.4 times to stay sharp.
    let scale = min(1.4, Double(height - 160) / Double(window.height), Double(width - 160) / Double(window.width))
    let size = CGSize(width: Double(window.width) * scale, height: Double(window.height) * scale)
    let frame = CGRect(x: (Double(width) - size.width) / 2, y: (Double(height) - size.height) / 2,
                       width: size.width, height: size.height)
    context.setShadow(offset: CGSize(width: 0, height: -24), blur: 60,
                      color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.4))
    context.interpolationQuality = .high
    context.draw(window, in: frame)
    let output = folder.appendingPathComponent(input.lastPathComponent)
    guard let image = context.makeImage(),
          let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { fail("cannot write \(output.path)") }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fail("cannot write \(output.path)") }
    print(output.path)
}
