#if DEBUG
import AppKit

/// Debug builds only: drive Nuviko from a file, for trying things without clicking.
/// NUVIKO_REMOTE=/path/file; each line written there is done once:
/// `tab library`, `detail velieko`, `install velieko [1.3.3]`, `update all`, `restore velieko`,
/// `remove velieko [settings]`, `check`, `tour next`, `tour finish`, `message`.
@MainActor enum Remote {
    static func start() {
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
        case "restore": if let app = app(1) { await hub.restorePrevious(app) }
        case "remove": if let app = app(1) { await hub.remove(app, withSettings: words.count > 2) }
        case "tour": words.last == "finish" ? Tour.shared.finish() : Tour.shared.next()
        case "message": hub.message = nil
        default: break
        }
    }
}
#endif
