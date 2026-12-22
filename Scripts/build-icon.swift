import AppKit

// App icon: four app tiles in the colours of the family, gathered on one shelf, with a spark of light.
func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func shadowed(_ blur: CGFloat, _ body: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = color(0x10082E, 0.42)
    shadow.shadowBlurRadius = blur * NSGraphicsContext.current!.cgContext.ctm.a
    shadow.shadowOffset = NSSize(width: 0, height: -10 * NSGraphicsContext.current!.cgContext.ctm.a)
    shadow.set()
    body()
    NSGraphicsContext.restoreGraphicsState()
}

func draw() {
    let base = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 200, yRadius: 200)
    NSGradient(colors: [color(0x1E1B4B), color(0x3B2A8C), color(0x6C3FD1)])!.draw(in: base, angle: -60)

    // A soft glow behind the tiles.
    NSGraphicsContext.saveGraphicsState()
    base.addClip()
    NSGradient(colors: [color(0xFFFFFF, 0.22), color(0xFFFFFF, 0)])!.draw(fromCenter: NSPoint(x: 512, y: 560), radius: 0, toCenter: NSPoint(x: 512, y: 560), radius: 420, options: [])
    NSGraphicsContext.restoreGraphicsState()

    // Velieko, Curviko, Widiko and Ikooniko.
    let tiles: [(NSRect, UInt32, UInt32)] = [
        (NSRect(x: 236, y: 532, width: 250, height: 250), 0x3FA9F5, 0x7A4DFF),
        (NSRect(x: 538, y: 532, width: 250, height: 250), 0xFF9F2E, 0xFF5CA8),
        (NSRect(x: 236, y: 230, width: 250, height: 250), 0x34C76A, 0x0A84FF),
        (NSRect(x: 538, y: 230, width: 250, height: 250), 0x6FD3FF, 0xB04CF0)
    ]
    for (rect, from, to) in tiles {
        let tile = NSBezierPath(roundedRect: rect, xRadius: 68, yRadius: 68)
        shadowed(36) { color(to).setFill(); tile.fill() }
        NSGradient(colors: [color(from), color(to)])!.draw(in: tile, angle: -50)
        // A little shine on top.
        NSGraphicsContext.saveGraphicsState()
        tile.addClip()
        NSGradient(colors: [color(0xFFFFFF, 0.32), color(0xFFFFFF, 0)])!.draw(in: NSRect(x: rect.minX, y: rect.midY, width: rect.width, height: rect.height / 2), angle: -90)
        NSGraphicsContext.restoreGraphicsState()
    }

    // Spark in the middle, where the tiles meet.
    func star(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        let path = NSBezierPath(), near = r * 0.12
        path.move(to: NSPoint(x: x, y: y + r))
        for (end, side) in [(NSPoint(x: x + r, y: y), NSPoint(x: x + near, y: y + near)), (NSPoint(x: x, y: y - r), NSPoint(x: x + near, y: y - near)),
                            (NSPoint(x: x - r, y: y), NSPoint(x: x - near, y: y - near)), (NSPoint(x: x, y: y + r), NSPoint(x: x - near, y: y + near))] {
            path.curve(to: end, controlPoint1: side, controlPoint2: side)
        }
        shadowed(20) { NSColor.white.setFill(); path.fill() }
    }
    star(512, 506, 96)

    // The dev build: an orange band across the corner, so the two are never mixed up.
    if isDev {
        NSGraphicsContext.saveGraphicsState()
        base.addClip()
        let band = NSAffineTransform()
        band.translateX(by: 760, yBy: 760)
        band.rotate(byDegrees: -45)
        band.concat()
        shadowed(16) { color(0xFF8A00).setFill(); NSBezierPath(rect: NSRect(x: -400, y: -62, width: 800, height: 124)).fill() }
        let text = NSAttributedString(string: "DEV", attributes: [.font: NSFont.systemFont(ofSize: 86, weight: .heavy), .foregroundColor: NSColor.white, .kern: 6])
        let size = text.size()
        text.draw(at: NSPoint(x: -size.width / 2, y: -size.height / 2 + 4))
        NSGraphicsContext.restoreGraphicsState()
    }
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let isDev = CommandLine.arguments.contains("--dev")
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
        NSGraphicsContext.current?.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        draw()
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try! image.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
    }
}
