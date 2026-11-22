import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Run from the project root: xcrun swift scripts/make-icon.swift Resources/FoldBar.icns
guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("Usage: make-icon.swift <output.icns>\n".utf8))
    exit(2)
}

let files = FileManager.default
let output = URL(fileURLWithPath: CommandLine.arguments[1])
let scratch = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let iconset = scratch.appendingPathComponent("FoldBar.iconset")
try files.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? files.removeItem(at: scratch) }
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}

func render(_ pixels: Int, destination: URL) throws {
    guard let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw CocoaError(.fileWriteUnknown) }
    context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 110, width: 824, height: 824), cornerWidth: 180, cornerHeight: 180, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -8 * CGFloat(pixels) / 1024), blur: 13 * CGFloat(pixels) / 1024,
                      color: color(0.02, 0.04, 0.08, 0.30))
    context.addPath(tile)
    context.setFillColor(color(0.08, 0.17, 0.22))
    context.fillPath()
    context.restoreGState()
    context.addPath(tile)
    context.clip()
    let tileGradient = CGGradient(colorsSpace: rgb, colors: [color(0.11, 0.38, 0.41), color(0.05, 0.12, 0.20)] as CFArray, locations: nil)!
    context.drawLinearGradient(tileGradient, start: CGPoint(x: 130, y: 900), end: CGPoint(x: 820, y: 145),
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])

    let center = CGPoint(x: 512, y: 569)
    context.setLineWidth(53)
    context.setLineCap(.round)
    context.setStrokeColor(color(0.56, 0.98, 0.89, 0.20))
    context.strokeEllipse(in: CGRect(x: 304, y: 361, width: 416, height: 416))
    context.setStrokeColor(color(0.57, 0.98, 0.85))
    context.addArc(center: center, radius: 208, startAngle: .pi * 0.47, endAngle: -.pi * 1.08, clockwise: true)
    context.strokePath()

    // A folded signal line sits inside the ring, with three meter segments underneath.
    context.setStrokeColor(color(0.94, 1, 0.98))
    context.setLineWidth(41)
    context.setLineJoin(.round)
    context.addLines(between: [CGPoint(x: 405, y: 547), CGPoint(x: 467, y: 601),
                               CGPoint(x: 530, y: 526), CGPoint(x: 617, y: 601)])
    context.strokePath()
    for i in 0..<3 {
        context.setFillColor(i < 2 ? color(0.58, 0.97, 0.85) : color(0.57, 0.90, 0.92, 0.30))
        let segment = CGRect(x: 314 + CGFloat(i) * 141, y: 247, width: 114, height: 46)
        context.addPath(CGPath(roundedRect: segment, cornerWidth: 23, cornerHeight: 23, transform: nil))
        context.fillPath()
    }
    guard let image = context.makeImage(),
          let encoder = CGImageDestinationCreateWithURL(destination as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(encoder, image, nil)
    guard CGImageDestinationFinalize(encoder) else { throw CocoaError(.fileWriteUnknown) }
}

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 2 ? "@2x" : ""
        try render(size * scale, destination: iconset.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
let convert = Process()
convert.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
convert.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try convert.run()
convert.waitUntilExit()
if convert.terminationStatus != 0 { throw CocoaError(.fileWriteUnknown) }
