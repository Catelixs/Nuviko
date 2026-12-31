#if DEBUG
import AppKit
import SwiftUI

/// NUVIKO_QUIET=1: an invisible window that looks active, for pictures with `picture` in NUVIKO_REMOTE.
final class QuietWindow: NSWindow {
    static let isOn = ProcessInfo.processInfo.environment["NUVIKO_QUIET"] != nil
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    /// Letters are drawn as sharp as the picture (NUVIKO_QUIET=4), not as sharp as the screen.
    override var backingScaleFactor: CGFloat {
        ProcessInfo.processInfo.environment["NUVIKO_QUIET"].flatMap(Double.init).map { max($0, super.backingScaleFactor) } ?? super.backingScaleFactor
    }
}

/// Debug builds only: drive Nuviko from a file, for trying things without clicking.
/// NUVIKO_REMOTE=/path/file; each line written there is done once:
/// `tab library`, `detail velieko`, `install velieko [1.3.3]`, `update all`, `restore velieko`,
/// `remove velieko [settings]`, `check`, `tour next`, `tour finish`, `message`, `close` (the window), `size 1140 1500`, `selfupdate`.
@MainActor enum Remote {
    static func start() {
        // NUVIKO_BARS=/path/file.png: every look of the progress bar in one picture.
        if let path = ProcessInfo.processInfo.environment["NUVIKO_BARS"] {
            let rows = VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(samples.enumerated()), id: \.offset) { _, sample in
                    HStack(spacing: 18) {
                        Text(sample.0).frame(width: 110, alignment: .leading)
                        ForEach(Array(ProgressLook.Fill.allCases.enumerated()), id: \.offset) { index, fill in
                            UpdateBar(part: [0.3, 0.6, 0.85][index], width: 150, look: { var look = sample.1; look.fill = fill; return look }())
                        }
                    }
                }
            }
            .padding(16).background(Color(white: 0.15)).environment(\.colorScheme, .dark).foregroundColor(.white)
            let renderer = ImageRenderer(content: rows)
            renderer.scale = 2
            if let image = renderer.nsImage, let tiff = image.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: path))
            }
        }
        guard let path = ProcessInfo.processInfo.environment["NUVIKO_REMOTE"] else { return }
        let file = URL(fileURLWithPath: path)
        try? Data().write(to: file)
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
            Task { @MainActor in
                guard let text = try? String(contentsOf: file, encoding: .utf8), !text.isEmpty else { return }
                try? Data().write(to: file)
                for line in text.split(separator: "\n") { await run(line.split(separator: " ").map(String.init)) }
            }
        }
    }

    private static var samples: [(String, ProgressLook)] {
        func look(_ shape: ProgressLook.Shape, wavy: Bool = false, dots: Bool = false) -> ProgressLook {
            var look = ProgressLook()
            (look.shape, look.wavy, look.pieces, look.colour, look.colour2) = (shape, wavy, dots ? .dots : .blocks, "#34C76A", "#A45CFF")
            return look
        }
        return [("line", look(.line)), ("wavy line", look(.line, wavy: true)), ("bar", look(.bar)), ("blocks", look(.shapes)),
                ("dots", look(.shapes, dots: true)), ("ring", look(.ring)), ("wavy ring", look(.ring, wavy: true))]
    }

    private static func run(_ words: [String]) async {
        let hub = Hub.shared
        func app(_ index: Int) -> CatalogApp? { words.count > index ? hub.apps.first { $0.id == words[index] } : nil }
        Log.info(.app, "Remote: \(words.joined(separator: " "))")
        switch words.first {
        case "tab": if let tab = words.count > 1 ? Tab(rawValue: words[1]) : nil { Navigation.shared.tab = tab }
        case "detail": Navigation.shared.tab = .library; Navigation.shared.detail = words.count > 1 ? words[1] : nil
        case "check": await hub.check()
        case "install":
            guard let app = app(1) else { return }
            if words.count > 2 {
                let all = (try? await GitHub.history(app.repository, diskImage: app.diskImage)) ?? []
                guard let chosen = all.first(where: { $0.version == words[2] }) else { Log.info(.app, "Remote: no \(words[2])"); return }
                await hub.install(app, version: chosen)
            } else { await hub.install(app) }
        case "update": await hub.updateAll()
        case "installall": await hub.installAll()
        case "restore": if let app = app(1) { await hub.restorePrevious(app) }
        case "remove": if let app = app(1) { await hub.remove(app, withSettings: words.count > 2) }
        case "find": Search.shared.open(); Search.shared.query = words.dropFirst().joined(separator: " ")
        case "go": if let first = Search.shared.results.first { Search.shared.go(first) }
        case "close": NSApp.windows.first { $0.isVisible && $0.styleMask.contains(.closable) }?.close()
        case "open": (NSApp.delegate as? AppDelegate)?.openWindow()
        case "windows":
            // Stress test: the window opened and closed again and again.
            for _ in 0..<(Int(words.last ?? "") ?? 20) {
                (NSApp.delegate as? AppDelegate)?.openWindow()
                try? await Task.sleep(nanoseconds: 60_000_000)
                NSApp.windows.first { $0.isVisible && $0.styleMask.contains(.closable) }?.close()
            }
            Log.info(.app, "Remote: windows done")
        case "many":
            // The same command many times at once: `many 10 install curviko`.
            await withTaskGroup(of: Void.self) { group in for _ in 0..<(Int(words[1]) ?? 10) { group.addTask { await run(Array(words.dropFirst(2))) } } }
        case "picture":
            // The window as a picture, also while the screen is locked: `picture /path/file.png [4]`, 4 times as sharp as a normal screen.
            guard words.count > 1, let view = NSApp.windows.first(where: { $0.isVisible && $0.styleMask.contains(.closable) })?.contentView?.superview,
                  let usual = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            var image = usual
            if words.count > 2, let sharp = Double(words[2]),
               let large = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width * sharp), pixelsHigh: Int(view.bounds.height * sharp),
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) {
                large.size = view.bounds.size
                image = large
            }
            view.cacheDisplay(in: view.bounds, to: image)
            try? image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: words[1]))
        case "size":
            guard words.count > 2, let wide = Double(words[1]), let high = Double(words[2]) else { return }
            NSApp.windows.first { $0.isVisible && $0.styleMask.contains(.closable) }?.setContentSize(NSSize(width: wide, height: high))
        case "tour": words.last == "finish" ? Tour.shared.finish() : Tour.shared.next()
        case "message": hub.message = nil
        // Stress tests: many changes or messages in a very short time.
        case "toggle":
            for _ in 0..<(Int(words.last ?? "") ?? 50) { AppSettings.shared.change { $0.compactCards.toggle() } }
        case "flood":
            let id = app(1)?.bundleID ?? "io.github.catelixs.curviko"
            for _ in 0..<(Int(words.last ?? "") ?? 200) {
                DistributedNotificationCenter.default().postNotificationName(Links.here, object: id,
                    userInfo: ["version": "9.9", "build": "1", "link": "1", "features": "status", "theme": "standard"], deliverImmediately: true)
            }
        case "askall": Links.shared.askAll()
        case "selfupdate":
            // Nuviko itself, as with the Update button in Settings.
            Updates.shared.check()
            for _ in 0..<40 where Updates.shared.available == nil { try? await Task.sleep(nanoseconds: 250_000_000) }
            if let release = Updates.shared.available { Updates.shared.install(release) } else { Log.info(.app, "Remote: no newer Nuviko") }
        default: break
        }
    }
}
#endif
