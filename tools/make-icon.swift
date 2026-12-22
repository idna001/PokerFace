// Draws the PokerFace app icon: the silver spade from the logo on a dark tile.
// Everything is drawn with plain paths, no SF Symbols (those may not be used in app icons).
//
//   make-icon <output.iconset> [preview.png]
//
// Then: iconutil -c icns <output.iconset>

import AppKit

/// The spade from the PokerFace logo (docs/brand/logo.svg), same path data, y axis flipped.
func logoSpade(center: CGPoint, height: CGFloat) -> NSBezierPath {
    // The path spans roughly x 6…94 and y 2.5…97.6 in the logo's own units.
    let s = height / 95.1
    var current = CGPoint.zero
    func map(_ q: CGPoint) -> CGPoint { CGPoint(x: center.x + (q.x - 49.85) * s, y: center.y - (q.y - 50.05) * s) }
    let path = NSBezierPath()
    func line(_ dx: CGFloat, _ dy: CGFloat) {
        current = CGPoint(x: current.x + dx, y: current.y + dy)
        path.line(to: map(current))
    }
    func curve(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ x: CGFloat, _ y: CGFloat) {
        let from = current
        current = CGPoint(x: from.x + x, y: from.y + y)
        path.curve(to: map(current), controlPoint1: map(CGPoint(x: from.x + x1, y: from.y + y1)),
                   controlPoint2: map(CGPoint(x: from.x + x2, y: from.y + y2)))
    }
    current = CGPoint(x: 86.8, y: 37.6)
    path.move(to: map(current))
    line(-34, -34)
    curve(-1.5, -1.5, -4, -1.5, -5.6, 0)
    line(-34.3, 34.4)
    curve(-9.1, 9.1, -9.1, 24.1, 0, 33.2)
    curve(4.6, 4.6, 10.6, 6.9, 16.6, 6.9)
    curve(4.4, 0, 8.8, -1.3, 12.7, -3.7)
    line(-8.7, 19.4)
    curve(-0.8, 1.8, 0.5, 3.7, 2.4, 3.7)
    line(28.1, 0)
    curve(1.9, 0, 3.2, -2, 2.4, -3.7)
    line(-8.7, -19.5)
    curve(3.9, 2.5, 8.3, 3.8, 12.8, 3.8)
    curve(6.2, 0, 12.4, -2.4, 17, -7.3)
    path.curve(to: map(CGPoint(x: 86.8, y: 37.6)), controlPoint1: map(CGPoint(x: 96.4, y: 61.5)),
               controlPoint2: map(CGPoint(x: 95.9, y: 46.7)))
    path.close()
    return path
}

/// Draws the icon into a 1024 × 1024 coordinate space.
func drawIcon() {
    // Rounded-square base with the usual macOS margin and drop shadow.
    let base = NSRect(x: 100, y: 100, width: 824, height: 824)
    let basePath = NSBezierPath(roundedRect: base, xRadius: 185, yRadius: 185)
    NSGraphicsContext.saveGraphicsState()
    let baseShadow = NSShadow()
    baseShadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    baseShadow.shadowBlurRadius = 24
    baseShadow.shadowOffset = NSSize(width: 0, height: -10)
    baseShadow.set()
    NSColor.black.setFill()
    basePath.fill()
    NSGraphicsContext.restoreGraphicsState()

    // A switched-off screen: near-black with a faint light from above.
    NSGradient(colors: [NSColor(red: 0.20, green: 0.205, blue: 0.22, alpha: 1),
                        NSColor(red: 0.03, green: 0.03, blue: 0.04, alpha: 1)])!
        .draw(in: basePath, angle: -90)
    NSColor.white.withAlphaComponent(0.14).setStroke()
    let rim = NSBezierPath(roundedRect: base.insetBy(dx: 3, dy: 3), xRadius: 182, yRadius: 182)
    rim.lineWidth = 6
    rim.stroke()

    // The logo's silver: #616161 → #e6e7e8 → #616161, left to right.
    let edge = NSColor(red: 0x61 / 255.0, green: 0x61 / 255.0, blue: 0x61 / 255.0, alpha: 1)
    let shine = NSColor(red: 0xe6 / 255.0, green: 0xe7 / 255.0, blue: 0xe8 / 255.0, alpha: 1)
    NSGradient(colors: [edge, shine, edge])!
        .draw(in: logoSpade(center: CGPoint(x: 512, y: 512), height: 540), angle: 0)
}

func render(pixels: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    ctx.imageInterpolation = .high
    ctx.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    drawIcon()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func writePNG(_ rep: NSBitmapImageRep, to path: String) {
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

let args = CommandLine.arguments
guard args.count >= 2 else {
    print("usage: make-icon <output.iconset> [preview.png]")
    exit(1)
}
let iconset = args[1]
try! FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    writePNG(render(pixels: points), to: "\(iconset)/icon_\(points)x\(points).png")
    writePNG(render(pixels: points * 2), to: "\(iconset)/icon_\(points)x\(points)@2x.png")
}
if args.count >= 3 { writePNG(render(pixels: 1024), to: args[2]) }
