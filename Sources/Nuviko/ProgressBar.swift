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
        HStack(spacing: 6) {
            // Still when nothing moves: no work for the Mac.
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || (part != nil && look.motion == .none && !waves))) { time in
                bar(look, t: reduceMotion ? 0 : time.date.timeIntervalSinceReferenceDate)
            }
            if look.showsPercent, let part {
                Text(Self.percent(part)).font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundColor(.secondary).frame(width: 34, alignment: .leading)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(L("Progress bar"))
        .accessibilityValue(part.map(Self.percent) ?? "")
    }

    static func percent(_ part: Double) -> String { "\(Int((min(max(part, 0), 1) * 100).rounded()))%" }

    // MARK: Where the filled part is

    /// Start and end of the filled part, 0...1. Without a known part: a piece that glides back and forth.
    private func span(_ t: Double) -> (Double, Double) {
        if let part { return (0, min(max(part, 0), 1)) }
        let piece = 0.32, start = (sin(t * 2.4) * 0.5 + 0.5) * (1 - piece)
        return (start, start + piece)
    }

    private var track: Color { Color.primary.opacity(0.13) }

    private func paint(_ look: ProgressLook) -> AnyShapeStyle {
        switch look.fill {
        case .theme: return AnyShapeStyle(style.accentColor)
        case .own: return AnyShapeStyle(Color(hex: look.colour))
        case .gradient: return AnyShapeStyle(LinearGradient(colors: [Color(hex: look.colour), Color(hex: look.colour2)], startPoint: .leading, endPoint: .trailing))
        }
    }

    private func pulse(_ look: ProgressLook, _ t: Double) -> Double {
        look.motion == .pulse ? 0.6 + 0.4 * (0.5 + 0.5 * sin(t * 3.2)) : 1
    }

    @ViewBuilder private func bar(_ look: ProgressLook, t: Double) -> some View {
        switch look.shape {
        case .line: line(look, t: t)
        case .ring: ring(look, t: t)
        case .bar, .shapes: blocks(look, t: t)
        }
    }

    // MARK: Line

    private func line(_ look: ProgressLook, t: Double) -> some View {
        let (start, end) = span(t), wavy = look.wavy
        let thick: CGFloat = wavy ? 3.5 : 4, height: CGFloat = wavy ? 11 : 4
        // A wave needs a little room from the flat rest, or it looks tangled.
        let gap = wavy ? Double(6 / width) : 0
        let phase = t * 2 * .pi * 0.7
        let stroke = StrokeStyle(lineWidth: thick, lineCap: .round)
        return ZStack {
            if start - gap > 0 { WaveLine(from: 0, to: start - gap).stroke(track, style: stroke) }
            if end + gap < 1 { WaveLine(from: end + gap, to: 1).stroke(track, style: stroke) }
            if end > start {
                WaveLine(from: start, to: end, amplitude: wavy ? 2.6 : 0, wavelength: 20, phase: phase)
                    .stroke(paint(look), style: stroke).opacity(pulse(look, t))
            }
        }
        .padding(.horizontal, thick / 2)
        .frame(width: width, height: height)
    }

    // MARK: Ring

    private func ring(_ look: ProgressLook, t: Double) -> some View {
        let wavy = look.wavy, size: CGFloat = wavy ? 26 : 18, thick: CGFloat = wavy ? 2.6 : 3.2
        let (start, end) = part == nil ? { let s = (t * 0.8).truncatingRemainder(dividingBy: 1); return (s, s + 0.28) }() : span(t)
        let gap = wavy ? 0.035 : 0
        let stroke = StrokeStyle(lineWidth: thick, lineCap: .round)
        let colours: AnyShapeStyle = look.fill == .gradient
            ? AnyShapeStyle(AngularGradient(colors: [Color(hex: look.colour), Color(hex: look.colour2)], center: .center, startAngle: .degrees(-90), endAngle: .degrees(270)))
            : paint(look)
        return ZStack {
            if end <= start { WaveRing(from: 0, to: 1).stroke(track, style: stroke) }
            else if end + gap < start + 1 - gap { WaveRing(from: end + gap, to: start + 1 - gap).stroke(track, style: stroke) }
            if end > start {
                WaveRing(from: start, to: end, amplitude: wavy ? 1.3 : 0, waves: 7, phase: t * 2 * .pi * 0.7)
                    .stroke(colours, style: stroke).opacity(pulse(look, t))
            }
        }
        .padding(thick / 2)
        .frame(width: size, height: size)
    }

    // MARK: Bar, blocks and dots

    private func blocks(_ look: ProgressLook, t: Double) -> some View {
        let h: CGFloat = look.shape == .bar ? 8 : look.pieces == .dots ? 7 : 8
        let (start, end) = span(t), x = width * start, filled = width * (end - start)
        return ZStack(alignment: .leading) {
            form(look, h).foregroundStyle(track)
            ZStack(alignment: .leading) {
                Rectangle().fill(paint(look))
                if look.motion == .shine {
                    let phase = (t * 0.55).truncatingRemainder(dividingBy: 1)
                    LinearGradient(colors: [.white.opacity(0), .white.opacity(0.45), .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 36, height: h)
                        .offset(x: phase * (width + 72) - 36)
                }
            }
            .frame(width: width, height: h)
            .opacity(pulse(look, t))
            .mask(alignment: .leading) {
                if look.shape == .bar {
                    Capsule().frame(width: filled > 0 ? max(h, filled) : 0, height: h).offset(x: x)
                } else {
                    form(look, h).mask(alignment: .leading) { Rectangle().frame(width: filled, height: h).offset(x: x) }
                }
            }
        }
        .frame(width: width, height: h)
    }

    @ViewBuilder private func form(_ look: ProgressLook, _ h: CGFloat) -> some View {
        if look.shape == .bar {
            Capsule().frame(width: width, height: h)
        } else if look.pieces == .blocks {
            HStack(spacing: 2.5) { ForEach(0..<10, id: \.self) { _ in RoundedRectangle(cornerRadius: 2) } }.frame(width: width, height: h)
        } else {
            HStack(spacing: 0) {
                ForEach(0..<9, id: \.self) { i in
                    Circle().frame(width: h, height: h)
                    if i < 8 { Spacer(minLength: 0) }
                }
            }
            .frame(width: width, height: h)
        }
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { time in
            let t = reduceMotion ? 2.6 : time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 6)
            let part: Double? = t < 4.5 ? (1 - cos(.pi * min(1, t / 4.2))) / 2 : nil
            HStack(spacing: 10) {
                UpdateBar(part: part, width: 200, look: look)
                Text(part == nil ? L("Installing…") : L("Downloading…")).font(.system(size: 12)).foregroundColor(.secondary)
                Spacer(minLength: 0)
            }
        }
        .frame(height: 26)
        .accessibilityHidden(true)
    }
}
