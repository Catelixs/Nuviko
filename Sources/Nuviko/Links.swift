import AppKit
import Combine

/// Nuviko Link: how Nuviko and the apps of the family talk. The other side is Shared/NuvikoLink.swift, the same file in
/// every app. Only harmless values go back and forth, such as the name of a theme; see docs/KOPPELING.md.
final class Links: ObservableObject {
    static let shared = Links()

    static let hello = Notification.Name("io.github.catelixs.nuviko.hello")
    static let here = Notification.Name("io.github.catelixs.nuviko.here")
    static let style = Notification.Name("io.github.catelixs.nuviko.style")
    /// The newest version of the link Nuviko knows.
    static let version = "1"

    /// What an app said about itself the last time.
    struct Link: Codable, Equatable {
        var version: String
        var build: String
        /// Version of the link.
        var link: String
        var features: [String]
        var theme: String
        var lastContact: Date

        func can(_ feature: String) -> Bool { features.contains(feature) }
    }

    /// By bundle ID; kept, so Nuviko also knows what an app can do while it is closed.
    @Published private(set) var links: [String: Link]
    /// A style for apps that were closed; they get it as soon as they say hello, also after Nuviko started again.
    @Published private(set) var waiting: [String: String] = [:]
    private var subscriptions = Set<AnyCancellable>()
    private var file: URL { AppInfo.support.appendingPathComponent("links.json") }

    private var waitingFile: URL { AppInfo.support.appendingPathComponent("waiting-styles.json") }

    /// Only for the tests; everything else uses `shared`.
    init() {
        links = (try? JSONDecoder().decode([String: Link].self, from: Data(contentsOf: AppInfo.support.appendingPathComponent("links.json")))) ?? [:]
        waiting = ((try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: waitingFile))) ?? [:]).filter { UITheme(rawValue: $0.value) != nil }
    }

    func start() {
        guard !AppInfo.isUnitTest else { return }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(answered(_:)), name: Self.here, object: nil, suspensionBehavior: .deliverImmediately)
        // An app that just opened says hello by itself; this is for apps that were open before Nuviko.
        askAll()
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didLaunchApplicationNotification)
            .compactMap { ($0.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier }
            .filter { id in Hub.shared.apps.contains { $0.bundleID == id } }
            .delay(for: .seconds(3), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.askAll() }.store(in: &subscriptions)
    }

    func askAll() {
        DistributedNotificationCenter.default().postNotificationName(Self.hello, object: nil, userInfo: nil, deliverImmediately: true)
    }

    @objc private func answered(_ note: Notification) {
        // Only apps of the family, and only what fits.
        guard let id = note.object as? String, Hub.shared.apps.contains(where: { $0.bundleID == id }), let info = note.userInfo as? [String: String] else { return }
        // Shown on the Integrations page: no line breaks or invisible characters that turn text around.
        func plain(_ text: String?, _ length: Int) -> String {
            String(String((text ?? "?").unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) && $0.properties.generalCategory != .format }).prefix(length))
        }
        let link = Link(version: plain(info["version"], 20), build: plain(info["build"], 20), link: plain(info["link"], 8),
                        features: (info["features"] ?? "").split(separator: ",").prefix(20).map { plain(String($0), 30) },
                        theme: plain(info["theme"] ?? "", 40), lastContact: Date())
        DispatchQueue.main.async { [self] in
            // Any program can post this, also thousands of times a second: take in at most two answers a second per
            // app (the newest one wins), so a flood costs nothing and does not push the real clues out of the log.
            if let last = lastTaken[id], Date().timeIntervalSince(last) < 0.5, Date() >= last {
                if pending.updateValue(link, forKey: id) == nil {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [self] in
                        if let newest = pending.removeValue(forKey: id) { take(newest, from: id) }
                    }
                }
                return
            }
            take(link, from: id)
        }
    }

    private var lastTaken: [String: Date] = [:]
    private var pending: [String: Link] = [:]
    private var lastLogged: [String: Date] = [:]

    private func take(_ link: Link, from id: String) {
        lastTaken[id] = Date()
        let app = Hub.shared.apps.first { $0.bundleID == id }
        if let old = links[id], old.version == link.version, old.build == link.build, old.link == link.link, old.features == link.features,
           old.theme == link.theme, link.lastContact.timeIntervalSince(old.lastContact) < 0.5 { return }
        if links[id].map({ $0.version != link.version || $0.link != link.link }) ?? true {
            // A real app changes its version only now and then; more often is someone else posting.
            if Date().timeIntervalSince(lastLogged[id] ?? .distantPast) > 30 {
                lastLogged[id] = Date()
                Log.info(.integration, "Connected: link \(link.link), features \(link.features.joined(separator: ", "))", app: app?.id)
            }
        } else {
            Log.debug(.integration, "Answered, theme \(link.theme)", app: app?.id)
        }
        links[id] = link
        save()
        if let theme = waiting[id] { wait(nil, for: id); if theme != link.theme, link.can("style") { send(theme, to: id) } }
    }

    // MARK: - For the window

    enum Status: Equatable {
        case notInstalled, noLink, closed, connected
        /// On this Mac, but not in Applications (a download left in Downloads, or a maker's build): Nuviko does not look after it.
        case outside(isOpen: Bool)

        var title: String {
            switch self {
            case .notInstalled: return L("Not installed")
            case .noLink: return L("No connection yet")
            case .closed: return L("Closed")
            case .connected: return L("Connected")
            case .outside(let isOpen): return isOpen ? L("Open, but not in Applications") : L("In another folder, not in Applications")
            }
        }
    }

    func status(_ app: CatalogApp) -> Status {
        guard Hub.shared.installed[app.id] != nil else {
            // An app that just answered, or a copy Nuviko knows of, is not "not installed": it is somewhere else.
            let isOpen = Installer.isRunning(app.bundleID)
            let known = isOpen || Hub.shared.workingCopies[app.id] != nil || Hub.shared.elsewhere[app.id] != nil
            return known ? .outside(isOpen: isOpen) : .notInstalled
        }
        guard links[app.bundleID] != nil else { return .noLink }
        return Installer.isRunning(app.bundleID) ? .connected : .closed
    }

    /// Installed apps that can take a style.
    var stylable: [CatalogApp] { Hub.shared.installedApps.filter { links[$0.bundleID]?.can("style") == true } }

    /// Asks one app and waits a moment for its answer.
    @MainActor func test(_ app: CatalogApp) async -> Bool {
        let before = links[app.bundleID]?.lastContact ?? .distantPast
        askAll()
        for _ in 0..<20 {
            try? await Task.sleep(nanoseconds: 100_000_000)
            if let now = links[app.bundleID]?.lastContact, now > before {
                Log.info(.integration, "Connection test: answered", app: app.id)
                return true
            }
        }
        Log.warning(.integration, Installer.isRunning(app.bundleID) ? "Connection test: no answer; this version may not have Nuviko Link" : "Connection test: the app is closed", app: app.id)
        return false
    }

    /// Gives every app that can take it the same window theme. Closed apps get it when they open.
    func applyStyle(_ theme: UITheme) {
        for app in stylable {
            let isOpen = Installer.isRunning(app.bundleID)
            if isOpen { send(theme.rawValue, to: app.bundleID) }
            wait(isOpen ? nil : theme, for: app.bundleID)
        }
        Log.info(.integration, "Style \(theme.rawValue) for " + stylable.map(\.name).joined(separator: ", "))
    }

    /// Remembers a style for an app that is closed; nil forgets it.
    func wait(_ theme: UITheme?, for id: String) {
        guard waiting[id] != theme?.rawValue else { return }
        waiting[id] = theme?.rawValue
        if waiting.isEmpty { try? FileManager.default.removeItem(at: waitingFile); return }
        try? FileManager.default.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
        try? JSONEncoder().encode(waiting).write(to: waitingFile, options: .atomic)
    }

    private func send(_ theme: String, to id: String) {
        DistributedNotificationCenter.default().postNotificationName(Self.style, object: id, userInfo: ["theme": theme], deliverImmediately: true)
    }

    /// Forgets what an app said, as if it never answered.
    func reset(_ app: CatalogApp) {
        links[app.bundleID] = nil
        wait(nil, for: app.bundleID)
        save()
        Log.info(.integration, "Connection reset", app: app.id)
        askAll()
    }

    private func save() {
        try? FileManager.default.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
        try? JSONEncoder().encode(links).write(to: file, options: .atomic)
    }
}
