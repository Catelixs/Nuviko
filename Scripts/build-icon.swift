import AppKit

// App icon: a mountain of apps. Big blocks at the bottom carry smaller ones, each app its own colour,
// and Nuviko sits on top with its wave, the same wave as its progress bar.
func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func hue(_ degrees: CGFloat, _ saturation: CGFloat, _ brightness: CGFloat) -> NSColor {
    let turn = (degrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
    return NSColor(calibratedHue: turn / 360, saturation: saturation, brightness: brightness, alpha: 1)
}

// Shadows are given in icon points; the context is scaled, shadows are not.
var scale: CGFloat { NSGraphicsContext.current!.cgContext.ctm.a }

func shadowed(_ blur: CGFloat, _ drop: CGFloat, _ alpha: CGFloat, _ body: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = color(0x05031A, alpha)
    shadow.shadowBlurRadius = blur * scale
    shadow.shadowOffset = NSSize(width: 0, height: -drop * scale)
    shadow.set()
    body()
    NSGraphicsContext.restoreGraphicsState()
}

// One app: a block with a face and a darker side, so it has some depth.
func block(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ turn: CGFloat, _ tint: CGFloat, wave: Bool = false) {
    NSGraphicsContext.saveGraphicsState()
    let place = NSAffineTransform()
    place.translateX(by: x, yBy: y)
    place.rotate(byDegrees: turn)
    place.concat()

    let radius = size * 0.26, depth = size * 0.09
    let face = NSBezierPath(roundedRect: NSRect(x: -size / 2, y: -size / 2, width: size, height: size), xRadius: radius, yRadius: radius)
    let side = NSBezierPath(roundedRect: NSRect(x: -size / 2, y: -size / 2 - depth, width: size, height: size), xRadius: radius, yRadius: radius)

    shadowed(size * 0.12, size * 0.05, 0.6) { hue(tint + 22, 0.85, 0.55).setFill(); side.fill() }
    NSGradient(colors: [hue(tint + 10, 0.8, 0.7), hue(tint + 26, 0.9, 0.48)])!.draw(in: side, angle: -90)
    shadowed(size * 0.16, size * 0.06, 0.45) { hue(tint, 0.7, 0.95).setFill(); face.fill() }
    NSGradient(colors: [hue(tint - 12, 0.62, 1), hue(tint + 22, 0.82, 0.88)])!.draw(in: face, angle: -55)

    // A little shine on the top half.
    NSGraphicsContext.saveGraphicsState()
    face.addClip()
    NSGradient(colors: [color(0xFFFFFF, 0.25), color(0xFFFFFF, 0)])!.draw(in: NSRect(x: -size / 2, y: 0, width: size, height: size / 2), angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    if wave {
        let line = NSBezierPath(), from = -size * 0.28, to = size * 0.28
        for (index, px) in stride(from: from, through: to, by: 2).enumerated() {
            let point = NSPoint(x: px, y: size * 0.08 * sin((px - from) / (to - from) * 2 * .pi * 1.25))
            index == 0 ? line.move(to: point) : line.line(to: point)
        }
        line.lineWidth = size * 0.13
        line.lineCapStyle = .round
        line.lineJoinStyle = .round
        NSColor.white.setStroke()
        line.stroke()
    }
    NSGraphicsContext.restoreGraphicsState()
}

func draw() {
    let base = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(colors: [color(0x2A2170), color(0x1A1442), color(0x0F0B2A)])!.draw(in: base, angle: -65)
    NSGraphicsContext.saveGraphicsState()
    base.addClip()
    // A soft glow behind the top of the mountain.
    NSGradient(colors: [color(0x8E7CFF, 0.28), color(0x8E7CFF, 0)])!.draw(fromCenter: NSPoint(x: 540, y: 760), radius: 0, toCenter: NSPoint(x: 540, y: 760), radius: 380, options: [])

    // Drawn from the top down, so every block rests on the ones below it. Every app has its own colour.
    let blocks: [(x: CGFloat, y: CGFloat, size: CGFloat, turn: CGFloat, tint: CGFloat)] = [
        (548, 776, 210, -13, 30),    // Nuviko on top, in the notch
        (412, 610, 185, 16, 100),    // green
        (660, 606, 200, -11, 195),   // sky
        (240, 436, 235, -14, 320),   // magenta
        (512, 424, 210, 9, 52),      // amber
        (782, 446, 250, 13, 150),    // teal
        (126, 236, 250, 11, 255),    // indigo
        (372, 212, 290, -6, 0),      // coral, the biggest one carries the most
        (650, 206, 280, 7, 225),     // blue
        (904, 222, 250, -12, 285)    // violet
    ]
    for (index, item) in blocks.enumerated() {
        block(item.x, item.y, item.size, item.turn, item.tint, wave: index == 0)
    }
    NSGraphicsContext.restoreGraphicsState()
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let pixels = size * factor
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
        NSGraphicsContext.current?.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        draw()
        let name = "icon_\(size)x\(size)\(factor == 2 ? "@2x" : "").png"
        try! image.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
    }
}
