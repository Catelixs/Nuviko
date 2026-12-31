import SwiftUI

/// The bar that shows how far an install or update is, in the look you chose on App style.
struct UpdateBar: View {
    /// 0...1, or nil while it is busy without knowing how far (installing, closing an app).
    let part: Double?
    var width: CGFloat = 120
    /// Only for the example on App style; otherwise the look of your style.
    var look: ProgressLook?
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.style) private var style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let look = look ?? settings.values.uiLook.progress
        let waves = look.wavy && look.shape.canWave
        let drawing = BarDrawing(look: look, width: width, accent: style.accentColor)
        // Still when nothing moves: no work for the Mac.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || (part != nil && look.motion == .none && !waves))) { time in
            Canvas { context, size in
                drawing.draw(&context, size, part: part, t: reduceMotion ? 0 : time.date.timeIntervalSinceReferenceDate)
            }
        }
        .frame(width: drawing.size(hasPart: part != nil).width, height: drawing.size(hasPart: part != nil).height)
        .accessibilityElement()
        .accessibilityLabel(L("Progress bar"))
        .accessibilityValue(part.map(Self.percent) ?? "")
    }

    static func percent(_ part: Double) -> String { "\(Int((min(max(part, 0), 1) * 100).rounded()))%" }
}

/// The bar and its percentage, drawn in one go. As separate views every step made SwiftUI measure the whole page again,
/// thirty times a second.
struct BarDrawing {
    let look: ProgressLook
    let width: CGFloat
    let accent: Color

    private var barSize: CGSize {
        switch look.shape {
        case .line: return CGSize(width: width, height: look.wavy ? 11 : 4)
        case .ring: return look.wavy ? CGSize(width: 26, height: 26) : CGSize(width: 18, height: 18)
        case .bar, .shapes: return CGSize(width: width, height: look.shape == .shapes && look.pieces == .dots ? 7 : 8)
        }
    }

    /// The percentage has its own room, so nothing moves while it counts.
    func size(hasPart: Bool) -> CGSize {
        look.showsPercent && hasPart ? CGSize(width: barSize.width + 40, height: max(barSize.height, 14)) : barSize
    }

    func draw(_ context: inout GraphicsContext, _ size: CGSize, part: Double?, t: Double) {
        let rect = CGRect(x: 0, y: (size.height - barSize.height) / 2, width: barSize.width, height: barSize.height)
        switch look.shape {
        case .line: line(context, rect, part, t)
        case .ring: ring(context, rect, part, t)
        case .bar, .shapes: blocks(context, rect, part, t)
        }
        if look.showsPercent, let part {
            context.draw(Text(UpdateBar.percent(part)).font(.system(size: 11, weight: .medium).monospacedDigit()).foregroundColor(.secondary),
                         at: CGPoint(x: rect.maxX + 6, y: size.height / 2), anchor: .leading)
        }
    }

    /// Start and end of the filled part, 0...1. Without a known part: a piece that glides back and forth.
    private func span(_ part: Double?, _ t: Double) -> (Double, Double) {
        if let part { return (0, min(max(part, 0), 1)) }
        let piece = 0.32, start = (sin(t * 2.4) * 0.5 + 0.5) * (1 - piece)
        return (start, start + piece)
    }

    private var track: GraphicsContext.Shading { .color(Color.primary.opacity(0.13)) }

    private func paint(_ rect: CGRect) -> GraphicsContext.Shading {
        switch look.fill {
        case .theme: return .color(accent)
        case .own: return .color(Color(hex: look.colour))
        case .gradient:
            return .linearGradient(Gradient(colors: [Color(hex: look.colour), Color(hex: look.colour2)]),
                                   startPoint: CGPoint(x: rect.minX, y: rect.midY), endPoint: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }

    private func pulse(_ t: Double) -> Double { look.motion == .pulse ? 0.6 + 0.4 * (0.5 + 0.5 * sin(t * 3.2)) : 1 }

    private func line(_ context: GraphicsContext, _ whole: CGRect, _ part: Double?, _ t: Double) {
        let (start, end) = span(part, t), wavy = look.wavy
        let thick: CGFloat = wavy ? 3.5 : 4, rect = whole.insetBy(dx: thick / 2, dy: 0)
        // A wave needs a little room from the flat rest, or it looks tangled.
        let gap = wavy ? Double(6 / width) : 0
        let stroke = StrokeStyle(lineWidth: thick, lineCap: .round)
        if start - gap > 0 { context.stroke(WaveLine(from: 0, to: start - gap).path(in: rect), with: track, style: stroke) }
        if end + gap < 1 { context.stroke(WaveLine(from: end + gap, to: 1).path(in: rect), with: track, style: stroke) }
        guard end > start else { return }
        var filled = context
        filled.opacity = pulse(t)
        filled.stroke(WaveLine(from: start, to: end, amplitude: wavy ? 2.6 : 0, wavelength: 20, phase: t * 2 * .pi * 0.7).path(in: rect), with: paint(rect), style: stroke)
    }

    private func ring(_ context: GraphicsContext, _ whole: CGRect, _ part: Double?, _ t: Double) {
        let wavy = look.wavy, thick: CGFloat = wavy ? 2.6 : 3.2, rect = whole.insetBy(dx: thick / 2, dy: thick / 2)
        let (start, end) = part == nil ? { let s = (t * 0.8).truncatingRemainder(dividingBy: 1); return (s, s + 0.28) }() : span(part, t)
        let gap = wavy ? 0.035 : 0
        let stroke = StrokeStyle(lineWidth: thick, lineCap: .round)
        let colours: GraphicsContext.Shading = look.fill == .gradient
            ? .conicGradient(Gradient(colors: [Color(hex: look.colour), Color(hex: look.colour2)]), center: CGPoint(x: rect.midX, y: rect.midY), angle: .degrees(-90))
            : paint(rect)
        if end <= start { context.stroke(WaveRing(from: 0, to: 1).path(in: rect), with: track, style: stroke) }
        else if end + gap < start + 1 - gap { context.stroke(WaveRing(from: end + gap, to: start + 1 - gap).path(in: rect), with: track, style: stroke) }
        guard end > start else { return }
        var filled = context
        filled.opacity = pulse(t)
        filled.stroke(WaveRing(from: start, to: end, amplitude: wavy ? 1.3 : 0, waves: 7, phase: t * 2 * .pi * 0.7).path(in: rect), with: colours, style: stroke)
    }

    private func blocks(_ context: GraphicsContext, _ rect: CGRect, _ part: Double?, _ t: Double) {
        let h = rect.height, (start, end) = span(part, t), x = rect.minX + rect.width * start, length = rect.width * (end - start)
        let form = form(rect)
        context.fill(form, with: track)
        guard length > 0 else { return }
        var filled = context
        filled.opacity = pulse(t)
        if look.shape == .bar {
            filled.clip(to: form)
            filled.clip(to: Path(roundedRect: CGRect(x: x, y: rect.minY, width: max(h, length), height: h), cornerRadius: h / 2))
        } else {
            filled.clip(to: form)
            filled.clip(to: Path(CGRect(x: x, y: rect.minY, width: length, height: h)))
        }
        filled.fill(Path(rect), with: paint(rect))
        if look.motion == .shine {
            let left = rect.minX + (t * 0.55).truncatingRemainder(dividingBy: 1) * (rect.width + 72) - 36
            filled.fill(Path(CGRect(x: left, y: rect.minY, width: 36, height: h)),
                        with: .linearGradient(Gradient(colors: [.white.opacity(0), .white.opacity(0.45), .white.opacity(0)]),
                                              startPoint: CGPoint(x: left, y: rect.midY), endPoint: CGPoint(x: left + 36, y: rect.midY)))
        }
    }

    private func form(_ rect: CGRect) -> Path {
        let h = rect.height
        if look.shape == .bar { return Path(roundedRect: rect, cornerRadius: h / 2) }
        var path = Path()
        if look.pieces == .blocks {
            let wide = (rect.width - 9 * 2.5) / 10
            for i in 0..<10 { path.addRoundedRect(in: CGRect(x: rect.minX + CGFloat(i) * (wide + 2.5), y: rect.minY, width: wide, height: h), cornerSize: CGSize(width: 2, height: 2)) }
        } else {
            for i in 0..<9 { path.addEllipse(in: CGRect(x: rect.minX + CGFloat(i) * (rect.width - h) / 8, y: rect.minY, width: h, height: h)) }
        }
        return path
    }
}

/// A straight or wavy line through the middle, from `from` to `to` (0...1 of the width).
struct WaveLine: Shape {
    var from: Double, to: Double
    var amplitude: CGFloat = 0, wavelength: CGFloat = 16, phase: Double = 0

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let first = rect.minX + rect.width * from, last = rect.minX + rect.width * to
        guard last > first else { return path }
        func point(_ x: CGFloat) -> CGPoint {
            CGPoint(x: x, y: rect.midY + amplitude * sin(2 * .pi * (x - rect.minX) / wavelength - phase))
        }
        path.move(to: point(first))
        if amplitude == 0 { path.addLine(to: point(last)); return path }
        var x = first
        while x < last { x = min(last, x + 1); path.addLine(to: point(x)) }
        return path
    }
}

/// A round or wavy circle, from `from` to `to` turns, starting at the top and going clockwise.
struct WaveRing: Shape {
    var from: Double, to: Double
    var amplitude: CGFloat = 0, waves: Double = 10, phase: Double = 0

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard to > from else { return path }
        let centre = CGPoint(x: rect.midX, y: rect.midY), radius = min(rect.width, rect.height) / 2 - amplitude
        let steps = max(2, Int((to - from) * 180))
        for step in 0...steps {
            let turn = from + (to - from) * Double(step) / Double(steps), angle = turn * 2 * .pi - .pi / 2
            let r = radius + amplitude * sin(waves * turn * 2 * .pi - phase)
            let point = CGPoint(x: centre.x + r * cos(angle), y: centre.y + r * sin(angle))
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}

/// The example on App style: a pretend download, then installing, over and over.
struct ProgressPreview: View {
    let look: ProgressLook
    @Environment(\.style) private var style
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activeState

    var body: some View {
        // Only an example: it stands still while you work in another window.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || activeState == .inactive)) { time in
            let t = reduceMotion ? 2.6 : time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 6)
            let part: Double? = t < 4.5 ? (1 - cos(.pi * min(1, t / 4.2))) / 2 : nil
            Canvas { context, size in
                let drawing = BarDrawing(look: look, width: 200, accent: style.accentColor), wide = drawing.size(hasPart: part != nil)
                context.draw(Text(part == nil ? L("Installing…") : L("Downloading…")).font(.system(size: 12)).foregroundColor(.secondary),
                             at: CGPoint(x: wide.width + 10, y: size.height / 2), anchor: .leading)
                drawing.draw(&context, CGSize(width: wide.width, height: size.height), part: part, t: reduceMotion ? 0 : time.date.timeIntervalSinceReferenceDate)
            }
        }
        .frame(height: 26)
        .accessibilityHidden(true)
    }
}
