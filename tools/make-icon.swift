// Draws the PokerFace app icon: an ace of spades on green poker felt.
// Everything is drawn with plain paths, no SF Symbols (those may not be used in app icons).
//
//   make-icon <output.iconset> [preview.png]
//
// Then: iconutil -c icns <output.iconset>

import AppKit

/// A spade made of two lobes, a pointed top and a flared stem.
/// Drawn in a unit box roughly from y = -0.62 to 0.95, centred on x = 0.
func spade(center: CGPoint, height: CGFloat) -> [NSBezierPath] {
    let s = height / 1.57
    let dy = -0.165 // vertical centre of the unit shape
    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: center.x + x * s, y: center.y + (y + dy) * s) }

    let top = NSBezierPath()
    top.move(to: p(0, 0.95))
    top.curve(to: p(0.585, 0.0), controlPoint1: p(0.16, 0.72), controlPoint2: p(0.585, 0.46))
    top.line(to: p(-0.585, 0.0))
    top.curve(to: p(0, 0.95), controlPoint1: p(-0.585, 0.46), controlPoint2: p(-0.16, 0.72))
    top.close()

    let r = 0.295 * s
    let left = NSBezierPath(ovalIn: NSRect(x: p(-0.29, -0.03).x - r, y: p(-0.29, -0.03).y - r, width: 2 * r, height: 2 * r))
    let right = NSBezierPath(ovalIn: NSRect(x: p(0.29, -0.03).x - r, y: p(0.29, -0.03).y - r, width: 2 * r, height: 2 * r))

    let stem = NSBezierPath()
    stem.move(to: p(-0.07, -0.05))
    stem.curve(to: p(-0.25, -0.62), controlPoint1: p(-0.07, -0.38), controlPoint2: p(-0.15, -0.58))
    stem.line(to: p(0.25, -0.62))
    stem.curve(to: p(0.07, -0.05), controlPoint1: p(0.15, -0.58), controlPoint2: p(0.07, -0.38))
    stem.close()

    return [top, left, right, stem]
}

func fillSpade(center: CGPoint, height: CGFloat, color: NSColor) {
    color.setFill()
    spade(center: center, height: height).forEach { $0.fill() }
}

/// Draws the icon into a 1024 × 1024 coordinate space.
func drawIcon() {
    let ink = NSColor(red: 0.07, green: 0.07, blue: 0.08, alpha: 1)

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

    // Poker felt: green gradient plus a soft light from above.
    NSGraphicsContext.saveGraphicsState()
    basePath.addClip()
    NSGradient(colors: [NSColor(red: 0.13, green: 0.55, blue: 0.33, alpha: 1),
                        NSColor(red: 0.03, green: 0.28, blue: 0.16, alpha: 1)])!
        .draw(in: base, angle: -90)
    NSGradient(colors: [NSColor.white.withAlphaComponent(0.16), NSColor.white.withAlphaComponent(0)])!
        .draw(fromCenter: CGPoint(x: 512, y: 760), radius: 0, toCenter: CGPoint(x: 512, y: 760), radius: 520, options: [])
    NSGraphicsContext.restoreGraphicsState()
    NSColor.white.withAlphaComponent(0.10).setStroke()
    let rim = NSBezierPath(roundedRect: base.insetBy(dx: 3, dy: 3), xRadius: 182, yRadius: 182)
    rim.lineWidth = 6
    rim.stroke()

    // The card, slightly tilted.
    NSGraphicsContext.saveGraphicsState()
    let transform = NSAffineTransform()
    transform.translateX(by: 512, yBy: 505)
    transform.rotate(byDegrees: -8)
    transform.concat()

    let card = NSRect(x: -205, y: -285, width: 410, height: 570)
    let cardPath = NSBezierPath(roundedRect: card, xRadius: 42, yRadius: 42)
    NSGraphicsContext.saveGraphicsState()
    let cardShadow = NSShadow()
    cardShadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
    cardShadow.shadowBlurRadius = 34
    cardShadow.shadowOffset = NSSize(width: 6, height: -16)
    cardShadow.set()
    NSColor(red: 0.985, green: 0.98, blue: 0.965, alpha: 1).setFill()
    cardPath.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSColor.black.withAlphaComponent(0.12).setStroke()
    cardPath.lineWidth = 3
    cardPath.stroke()

    fillSpade(center: .zero, height: 300, color: ink)

    // Corner indices: "A" with a small spade, top left and (rotated) bottom right.
    let font = NSFont.systemFont(ofSize: 78, weight: .heavy)
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
    for flip in [false, true] {
        NSGraphicsContext.saveGraphicsState()
        if flip {
            let r = NSAffineTransform()
            r.rotate(byDegrees: 180)
            r.concat()
        }
        let a = NSAttributedString(string: "A", attributes: attrs)
        let size = a.size()
        let cx = card.minX + 62
        a.draw(at: CGPoint(x: cx - size.width / 2, y: card.maxY - 30 - size.height))
        fillSpade(center: CGPoint(x: cx, y: card.maxY - 140), height: 52, color: ink)
        NSGraphicsContext.restoreGraphicsState()
    }
    NSGraphicsContext.restoreGraphicsState()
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
