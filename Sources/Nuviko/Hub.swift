import AppKit
import Combine

/// Which page the window shows.
enum Tab: String, CaseIterable {
    case home, look, settings
    /// Only in Developer Mode.
    case developer, inspector, integrations, logs, releases

    static let forEveryone: [Tab] = [.home, .look, .settings]
    static let forDevelopers: [Tab] = [.developer, .inspector, .integrations, .logs, .releases]

    /// What the sidebar shows now.
    static var visible: [Tab] { forEveryone + (AppInfo.showsDeveloper ? forDevelopers : []) }

    var isForDevelopers: Bool { Self.forDevelopers.contains(self) }

    var title: String {
        switch self {
        case .home: return L("Home")
        case .look: return L("App style")
        case .settings: return L("Settings")
        case .developer: return L("Dashboard")
        case .inspector: return L("App Inspector")
        case .integrations: return L("Integrations")
        case .logs: return L("Logs")
        case .releases: return L("Releases")
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house"
        case .look: return "paintpalette"
        case .settings: return "gearshape"
        case .developer: return "gauge.with.dots.needle.67percent"
        case .inspector: return "magnifyingglass"
        case .integrations: return "link"
        case .logs: return "list.bullet.rectangle"
        case .releases: return "shippingbox"
        }
    }
}

final class Navigation: ObservableObject {
    static let shared = Navigation()
    @Published var tab = Tab.home { didSet { if tab != .home { detail = nil } } }
    /// The app whose page is open on Home.
    @Published var detail: String?
    /// The app the inspector looks at.
    @Published var inspected: String?

    /// The page itself: Home with all apps, not the app that was open there.
    func show(_ page: Tab) {
        tab = page
        detail = nil
    }

    func show(_ app: CatalogApp) {
        tab = .home
        detail = app.id
    }
}

/// One finished install or update, for the history in the settings.
struct HistoryEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    let date: Date
    let app: String
    let name: String
    /// Nil for a new install.
    let from: String?
    let to: String
    let succeeded: Bool
}

/// What Nuviko knows about one app.
enum AppState: Equatable {
    /// Still asking GitHub.
    case checking
    /// Nothing published yet.
    case comingSoon
    case notInstalled(GitHub.Release)
    case upToDate(String)
    case update(from: String, to: GitHub.Release)
    /// Installed, but GitHub could not be asked.
    case installed(String)
    /// Needs a newer macOS.
    case tooOld(String)
    case unreachable
    /// Looking every day is off, and nobody looked since the start.
    case notChecked
    /// Only for the makers: a build of their own, outside the Applications folder. Nuviko does not touch it.
    case workingCopy(String?)

    var isUpdate: Bool { if case .update = self { return true } else { return false } }
}

enum Activity: Equatable {
    case downloading(Double), installing, quitting, removing
}

/// New apps that are being installed. One app opens when it is ready; with a few at the same time nothing opens, or
/// every app would jump in front of the last one.
struct NewInstalls {
    private var busy: Set<String> = []
    private var isTogether = false

    /// `together`: chosen as a group, even when only one of them is left.
    mutating func start(_ id: String, together: Bool = false) {
        busy.insert(id)
        if together || busy.count > 1 { isTogether = true }
    }

    /// Whether this app may open now. After the last one everything starts afresh.
    mutating func finish(_ id: String) -> Bool {
        guard busy.remove(id) != nil else { return false }
        defer { if busy.isEmpty { isTogether = false } }
        return !isTogether
    }
}

/// All apps of the family on this Mac and on GitHub, and what is being done with them.
final class Hub: ObservableObject {
    static let shared = Hub()

    @Published private(set) var apps: [CatalogApp] = Catalog.load()
    /// Where each app is on this Mac.
    @Published private(set) var installed: [String: URL] = [:]
    /// The version of each installed app, read once per scan instead of at every redraw.
    @Published private(set) var versions: [String: String] = [:]
    /// With developer access: builds of the makers outside the Applications folder, such as in a project folder.
    /// Nuviko shows them, but never installs over them, updates or removes them.
    @Published private(set) var workingCopies: [String: URL] = [:]
    /// Copies someone downloaded and left in Downloads, on the Desktop or in Documents. Nuviko cannot update those.
    @Published var elsewhere: [String: ElsewhereCopy] = [:]
    @Published private(set) var releases: [String: GitHub.Release] = [:]
    /// Apps that have nothing on GitHub yet.
    @Published private(set) var unpublished: Set<String> = []
    @Published private(set) var activity: [String: Activity] = [:]
    @Published private(set) var isChecking = false
    @Published private(set) var lastCheck: Date?
    /// GitHub could not be asked about one or more apps the last time: what is known may be old.
    @Published private(set) var lastCheckFailed = false
    @Published var message: String?
    /// The apps in the message that they are installed, while it is still there.
    private var newInstalls = NewInstalls()
    private var welcomed: (names: [String], text: String?) = ([], nil)
    /// What went wrong with an app the last time, in plain words, until it is tried again.
    @Published private(set) var failures: [String: String] = [:]
    /// What "Try again" does after a failure, when that is not installing the newest version.
    private enum Retry { case version(GitHub.Release), previous }
    private var retries: [String: Retry] = [:]
    /// When each app was last opened, as far as macOS and Nuviko know.
    @Published private(set) var lastUsed: [String: Date] = [:]
    @Published private(set) var history: [HistoryEntry] = Hub.loadHistory()

    /// How much room each app takes on this Mac.
    @Published private(set) var sizes: [String: Int64] = [:]
    /// Where and which version was measured, so the same app is not measured at every look around.
    private var measured: [String: String] = [:]

    private var subscriptions = Set<AnyCancellable>()
    /// How long an answer of GitHub stays fresh when someone asks again by hand.
    static let coolDown: TimeInterval = 30
    private var timer: Timer?

    private init() {}

    func start() {
        Installer.tidy()
        DispatchQueue.global(qos: .utility).async { Installer.clearLeftOvers() }
        scan()
        let workspace = NSWorkspace.shared.notificationCenter
        // Apps that were installed, moved or removed by hand.
        // Only when an app of the family starts or stops, or the Mac wakes; other apps do not matter here.
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification, NSWorkspace.didWakeNotification] {
            workspace.publisher(for: name)
                .filter { note in
                    guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return true }
                    return app.bundleIdentifier?.hasPrefix("io.github.catelixs.") == true
                }
                .debounce(for: .seconds(1), scheduler: DispatchQueue.main).sink { [weak self] _ in self?.scan() }.store(in: &subscriptions)
        }
        // Spotlight is not always quick to notice that an app was opened.
        workspace.publisher(for: NSWorkspace.didLaunchApplicationNotification).receive(on: DispatchQueue.main).sink { [weak self] note in
            guard let self, let id = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier,
                  let app = self.apps.first(where: { $0.bundleID == id }) else { return }
            self.lastUsed[app.id] = Date()
            Log.debug(.integration, "\(app.name) was opened", app: app.id)
        }.store(in: &subscriptions)
        Log.info(.app, "Nuviko \(AppInfo.version) (\(AppInfo.build)) started\(AppInfo.isDeveloper ? ", developer access" : "")")
        Task { await check(quietly: true) }
        // Nuviko often stays in the menu bar for weeks.
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in Task { await self?.check(quietly: true) } }
        timer?.tolerance = 600
        // Back online after a check that could not reach GitHub: ask again, so nobody has to wait six hours.
        NuvikoOnline.shared.$isOnline.removeDuplicates().dropFirst().filter { $0 }
            .delay(for: .seconds(3), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.lastCheckFailed || self.lastCheck == nil else { return }
                Task { await self.check(quietly: true) }
            }.store(in: &subscriptions)
    }

    // MARK: - What there is

    func state(_ app: CatalogApp) -> AppState {
        let version = versions[app.id]
        if version == nil, let copy = workingCopies[app.id] { return .workingCopy(Installer.version(of: copy)) }
        if let release = releases[app.id] {
            guard let version else { return app.runsOnThisMac ? .notInstalled(release) : .tooOld(app.minimumSystem) }
            return GitHub.isNewer(release.version, than: version) && app.runsOnThisMac ? .update(from: version, to: release) : .upToDate(version)
        }
        if let version { return isChecking && lastCheck == nil ? .checking : .installed(version) }
        if unpublished.contains(app.id) { return .comingSoon }
        if isChecking { return .checking }
        guard lastCheck == nil else { return .unreachable }
        // Right after the start the daily check is on its way; without it nobody is looking, so do not say so.
        return AppSettings.shared.values.checksForUpdates && !SafeStart.isOn ? .checking : .notChecked
    }

    var updates: [CatalogApp] { apps.filter { state($0).isUpdate } }
    /// The updates "Update all" does: not the apps that were put back on purpose.
    var allowedUpdates: [CatalogApp] { updates.filter { AppSettings.shared.values.held[$0.id] == nil } }
    var installedApps: [CatalogApp] { apps.filter { installed[$0.id] != nil } }

    /// Looks where the apps are. Only copies in an Applications folder count: builds and disk images do not.
    func scan() {
        var found: [String: URL] = [:]
        for app in apps {
            if let url = Self.locate(app.bundleID) { found[app.id] = url }
        }
        if found != installed {
            for (id, url) in found where installed[id] != url { Log.debug(.app, "Found at \(Log.mask(url))", app: id) }
            installed = found
        }
        let read = found.compactMapValues(Installer.version)
        if read != versions {
            for id in Set(read.keys).union(versions.keys) where read[id] != versions[id] { AppIcons.forget(id) }
            versions = read
        }
        let copies = AppInfo.isDeveloper ? Dictionary(uniqueKeysWithValues: apps.compactMap { app in
            found[app.id] == nil ? Self.workingCopy(app.bundleID).map { (app.id, $0) } : nil
        }) : [:]
        if copies != workingCopies { workingCopies = copies }
        // An update that failed here may have worked elsewhere, such as in the app itself.
        for (id, _) in failures {
            guard let app = apps.first(where: { $0.id == id }) else { failures[id] = nil; continue }
            if found[id] != nil && !state(app).isUpdate { failures[id] = nil }
        }
        lookElsewhere()
        for (id, url) in found {
            if let used = Self.lastOpened(url), used > (lastUsed[id] ?? .distantPast) { lastUsed[id] = used }
        }
        measure()
    }

    private func measure() {
        for id in measured.keys where installed[id] == nil { (measured[id], sizes[id]) = (nil, nil) }
        for (id, url) in installed {
            let copy = url.path + " " + (versions[id] ?? "")
            guard measured[id] != copy else { continue }
            measured[id] = copy
            Task { @MainActor in
                let size = await Task.detached(priority: .utility) { Diagnostics.folderSize(url) }.value
                // Updated or removed in the meantime: that copy is measured on its own.
                if measured[id] == copy { sizes[id] = size }
            }
        }
    }

    /// Before the first app: the home page says welcome instead of "Home".
    var isWelcoming: Bool { installed.isEmpty }

    /// All apps in your own order, hidden ones too.
    var ordered: [CatalogApp] {
        let order = AppSettings.shared.values.appOrder
        let place = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return apps.enumerated().sorted { a, b in
            switch (place[a.element.id], place[b.element.id]) {
            case let (x?, y?): return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return a.offset < b.offset
            }
        }.map(\.element)
    }

    /// What Home shows: your order, without the apps you hid.
    var arranged: [CatalogApp] {
        let hidden = Set(AppSettings.shared.values.hiddenApps)
        return ordered.filter { !hidden.contains($0.id) }
    }

    private static func lastOpened(_ app: URL) -> Date? {
        guard let item = MDItemCreateWithURL(nil, app as CFURL) else { return nil }
        return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
    }

    static func locate(_ bundleID: String) -> URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path
        var places = ["/Applications", home]
        #if DEBUG
        if let test = ProcessInfo.processInfo.environment["NUVIKO_APPLICATIONS"] { places = [test] }
        #endif
        let all = NSWorkspace.shared.urlsForApplications(withBundleIdentifier: bundleID).filter { url in places.contains { url.path.hasPrefix($0 + "/") } }
        // Launch Services also knows copies that were removed meanwhile.
        let present = all.filter { FileManager.default.fileExists(atPath: $0.path) && Installer.identifier(of: $0) == bundleID }
        if let first = present.first { return present.max { (Installer.version(of: $0) ?? "0").compare(Installer.version(of: $1) ?? "0", options: .numeric) == .orderedAscending } ?? first }
        // Launch Services may not have seen a copy that was just put there.
        for place in places {
            guard let items = try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: place), includingPropertiesForKeys: nil) else { continue }
            if let app = items.first(where: { $0.pathExtension == "app" && Installer.identifier(of: $0) == bundleID }) { return app }
        }
        return nil
    }

    /// A build of the maker outside the Applications folders: the one that is running, otherwise the newest one macOS
    /// knows. Not on a disk image, in the Trash, in a build folder or in a temporary folder.
    static func workingCopy(_ bundleID: String) -> URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let skipped = ["/Volumes/", "/.Trash/", "/.build/", "/DerivedData/", "/private/", "/var/folders/", "/tmp/"]
        func fits(_ url: URL) -> Bool {
            let path = url.resolvingSymlinksInPath().path
            return path.hasSuffix(".app") && !path.hasPrefix("/Applications/") && !path.hasPrefix(home + "/Applications/")
                && !skipped.contains { path.contains($0) } && FileManager.default.fileExists(atPath: path) && Installer.identifier(of: url) == bundleID
        }
        if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).compactMap(\.bundleURL).first(where: fits) { return running }
        func changed(_ url: URL) -> Date { (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
        return NSWorkspace.shared.urlsForApplications(withBundleIdentifier: bundleID).filter(fits).max { changed($0) < changed($1) }
    }

    /// Asks GitHub for the newest list and the newest version of every app.
    @MainActor func check(quietly: Bool = false) async {
        guard !isChecking else { return }
        // "Check now" pressed again and again: GitHub allows 60 questions an hour, so a fresh answer is used again.
        if !quietly, !lastCheckFailed, let last = lastCheck, Date().timeIntervalSince(last) < Self.coolDown, Date() >= last {
            Updates.shared.check()
            Log.debug(.update, "Checked \(Int(Date().timeIntervalSince(last))) s ago; the answer is still fresh")
            return
        }
        if quietly && (!AppSettings.shared.values.checksForUpdates || SafeStart.isOn) { return }
        isChecking = true
        // "Check now" is also for Nuviko itself.
        if !quietly { Updates.shared.check() }
        Log.info(.update, quietly ? "Checking for new versions (automatic)" : "Checking for new versions")
        if let fresh = await Catalog.fetch(), fresh != apps { apps = fresh; scan() }
        scan()
        var found: [String: GitHub.Release] = [:], none: Set<String> = [], unasked: Set<String> = [], failed = false, pause: Date?? = nil
        await withTaskGroup(of: (String, GitHub.Release?, Bool, Date??).self) { group in
            for app in apps {
                group.addTask {
                    do { return (app.id, try await GitHub.latest(app.repository, diskImage: app.diskImage), true, nil) } catch {
                        Log.warning(.update, "GitHub could not be asked", app: app.id, detail: Log.describe(error))
                        // GitHub allows 60 questions an hour without an account.
                        if case let GitHub.Problem.limit(reset) = error { return (app.id, nil, false, .some(reset)) }
                        return (app.id, nil, false, nil)
                    }
                }
            }
            for await (id, release, answered, limit) in group {
                if let release { found[id] = release } else if answered { none.insert(id) } else { failed = true; unasked.insert(id) }
                if let limit { pause = limit }
            }
        }
        // What could not be asked keeps what was known.
        for (id, release) in releases where found[id] == nil && !none.contains(id) { found[id] = release }
        releases = found
        unpublished = none.union(unpublished.intersection(unasked))
        lastCheckFailed = failed
        lastCheck = Date()
        isChecking = false
        Log.info(.update, "Checked: " + apps.map { app in "\(app.name) \(found[app.id]?.version ?? (none.contains(app.id) ? "unpublished" : "?"))" }.joined(separator: ", ")
                 + (updates.isEmpty ? "; no updates" : "; updates for " + updates.map(\.name).joined(separator: ", ")))
        if !quietly && failed {
            if let pause { message = pause.map { L("GitHub wants a break until %@.", $0.time) } ?? L("GitHub wants a short break.") }
            else { message = L("Could not ask GitHub. Are you online?") }
        }
        await AppIcons.fetchMissing(apps)
        if quietly && AppSettings.shared.values.updatesAutomatically { await updateQuietly() }
    }

    // MARK: - Doing things

    /// The same thing that went wrong: the older version someone chose, putting back, or otherwise the newest one.
    @MainActor func tryAgain(_ app: CatalogApp) async {
        switch retries[app.id] {
        case .version(let release): await install(app, version: release)
        case .previous: await restorePrevious(app)
        case nil: await install(app)
        }
    }

    /// The newest version, or `chosen`: an older one from the version history.
    @MainActor func install(_ app: CatalogApp, version chosen: GitHub.Release? = nil, together: Bool = false) async {
        guard activity[app.id] == nil, let release = chosen ?? releases[app.id] else { return }
        // Offline the download cannot start: say so instead of an error halfway.
        guard NuvikoOnline.shared.isOnline else { message = L("You are offline. Installing and updating work again once you are online."); return }
        let isOlder = chosen.map { new in versions[app.id].map { GitHub.isNewer($0, than: new.version) } ?? false } ?? false
        let existing = installed[app.id]
        let old = existing.flatMap(Installer.version)
        // A second press (from the menu bar, a quick double click, or after the first install finished) must not
        // download the same version again and keep it as its own "previous version".
        if existing != nil, let old, old == release.version { Log.debug(.install, "Already at \(old); nothing to do", app: app.id); return }
        let wasOpen = existing.map { Installer.isRunning(app.bundleID, at: $0) } ?? false
        failures[app.id] = nil
        retries[app.id] = chosen.map(Retry.version)
        let category: Log.Category = existing == nil ? .install : .update
        Log.info(category, existing == nil ? "Install \(release.version) started" : "Update \(old ?? "?") → \(release.version) started", app: app.id)
        if existing != nil && wasOpen {
            activity[app.id] = .quitting
            Log.info(category, "Asking the app to quit", app: app.id)
            guard await Installer.quit(app.bundleID, at: existing) else {
                activity[app.id] = nil
                fail(app, category, Installer.Problem.stillOpen(app.name), from: old, to: release.version)
                return
            }
        }
        activity[app.id] = .downloading(0)
        if existing == nil { newInstalls.start(app.id, together: together) }
        do {
            let place = try await Installer.install(name: app.name, bundleID: app.bundleID, release: release, replacing: existing) { [weak self] part in
                if case .downloading = self?.activity[app.id] { self?.activity[app.id] = part < 1 ? .downloading(part) : .installing }
            }
            activity[app.id] = nil
            scan()
            Log.info(category, "Done: \(release.version) is at \(Log.mask(place))", app: app.id)
            record(app, from: old, to: release.version, succeeded: true)
            // The maker's own download does not count as someone else's.
            OwnDownloads.shared.note(app.id, version: release.version)
            // Back to an older one: it stays there until you update it yourself. The newest one: it updates by itself again.
            AppSettings.shared.change { $0.held[app.id] = isOlder ? release.version : nil }
            if existing == nil {
                welcome(app)
                if newInstalls.finish(app.id) { Installer.reopen(place, inBackground: false) }
            } else {
                message = L("%@ is updated to version %@.", app.name, release.version)
                if wasOpen { Installer.reopen(place, inBackground: true) }
            }
        } catch {
            activity[app.id] = nil
            _ = newInstalls.finish(app.id)
            fail(app, category, error, from: old, to: release.version)
            if wasOpen, let existing { Installer.reopen(existing, inBackground: true) }
        }
    }

    /// Installing a few apps in a row: one message that names them all, instead of only the last one.
    @MainActor private func welcome(_ app: CatalogApp) {
        if message == nil || message != welcomed.text { welcomed.names = [] }
        welcomed.names.append(app.name)
        welcomed.text = Self.welcomeText(welcomed.names)
        message = welcomed.text
    }

    static func welcomeText(_ names: [String]) -> String {
        guard names.count > 1 else { return L("%@ is installed. Have fun!", names.first ?? "") }
        let list = ListFormatter()
        list.locale = Translations.locale
        return L("%@ are installed. Have fun!", list.string(from: names) ?? names.joined(separator: ", "))
    }

    /// Plain words for the user, the details for the logs.
    @MainActor private func fail(_ app: CatalogApp, _ category: Log.Category, _ error: Error, from old: String?, to new: String) {
        let words = (error as? LocalizedError)?.errorDescription ?? L("Something went wrong. Try the download from GitHub.")
        failures[app.id] = words
        message = words
        Log.error(category, "Failed: \(old ?? "new") → \(new)", app: app.id, error: error)
        record(app, from: old, to: new, succeeded: false)
    }

    private func record(_ app: CatalogApp, from old: String?, to new: String, succeeded: Bool) {
        history.insert(HistoryEntry(date: Date(), app: app.id, name: app.name, from: old, to: new, succeeded: succeeded), at: 0)
        if history.count > 200 { history.removeLast(history.count - 200) }
        try? FileManager.default.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
        try? JSONEncoder().encode(history).write(to: Self.historyFile, options: .atomic)
    }

    private static var historyFile: URL { AppInfo.support.appendingPathComponent("history.json") }
    private static func loadHistory() -> [HistoryEntry] {
        guard let data = try? Data(contentsOf: historyFile) else { return [] }
        if let read = try? JSONDecoder().decode([HistoryEntry].self, from: data) { return read }
        // Damaged: keep it, so the next update does not write over it.
        AppSettings.keepBroken(historyFile)
        Log.warning(.app, "The update history could not be read; the damaged file is kept")
        return []
    }

    func clearHistory() {
        history = []
        try? FileManager.default.removeItem(at: Self.historyFile)
    }

    /// What "Install all" installs: the apps you see that are not on this Mac yet and not on their way.
    var missing: [(app: CatalogApp, release: GitHub.Release)] {
        arranged.compactMap { app in
            guard activity[app.id] == nil, case .notInstalled(let release) = state(app) else { return nil }
            return (app, release)
        }
    }

    /// All of them at the same time; nothing opens by itself.
    @MainActor func installAll() async {
        await withTaskGroup(of: Void.self) { group in
            for (app, _) in missing { group.addTask { await self.install(app, together: true) } }
        }
    }

    @MainActor func updateAll() async {
        // An app that was put back stays where it is; its own Update button still works.
        for app in updates where AppSettings.shared.values.held[app.id] == nil { await install(app) }
        if updates.isEmpty, message == nil { message = L("All your apps are up to date.") }
    }

    /// Only apps that are not open, so nobody is interrupted.
    @MainActor private func updateQuietly() async {
        guard NuvikoOnline.shared.isOnline else { return }
        for app in updates where !Installer.isRunning(app.bundleID, at: installed[app.id]) && AppSettings.shared.values.held[app.id] == nil { await install(app) }
    }

    /// Puts back the version that was there before the last update, from this Mac; no download needed.
    @MainActor func restorePrevious(_ app: CatalogApp) async {
        guard activity[app.id] == nil, let current = installed[app.id], let kept = Installer.previous(app.name, besides: versions[app.id]) else { return }
        let old = versions[app.id], wasOpen = Installer.isRunning(app.bundleID, at: current)
        failures[app.id] = nil
        retries[app.id] = .previous
        Log.info(.install, "Putting back \(kept.version) in place of \(old ?? "?")", app: app.id)
        activity[app.id] = .quitting
        guard await Installer.quit(app.bundleID, at: current) else {
            activity[app.id] = nil
            fail(app, .install, Installer.Problem.stillOpen(app.name), from: old, to: kept.version)
            return
        }
        activity[app.id] = .installing
        do {
            let place = try await Task.detached { try Installer.restorePrevious(name: app.name, bundleID: app.bundleID, at: current) }.value
            activity[app.id] = nil
            scan()
            record(app, from: old, to: kept.version, succeeded: true)
            let isOlder = old.map { GitHub.isNewer($0, than: kept.version) } ?? false
            AppSettings.shared.change { $0.held[app.id] = isOlder ? kept.version : nil }
            message = L("%@ is back to version %@.", app.name, kept.version)
            if wasOpen { Installer.reopen(place, inBackground: true) }
        } catch {
            activity[app.id] = nil
            fail(app, .install, error, from: old, to: kept.version)
            if wasOpen { Installer.reopen(current, inBackground: true) }
        }
    }

    /// Lets an app that was put back update by itself again.
    func release(_ app: CatalogApp) {
        AppSettings.shared.change { $0.held[app.id] = nil }
        Log.info(.update, "Updates by itself again", app: app.id)
    }

    func open(_ app: CatalogApp) {
        guard let url = installed[app.id] ?? workingCopies[app.id] else { return }
        Installer.reopen(url, inBackground: false)
        lastUsed[app.id] = Date()
    }

    func showInFinder(_ app: CatalogApp) {
        guard let url = installed[app.id] ?? workingCopies[app.id] else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// Moves the app to the Trash, and its settings too when asked. Everything can be taken back out of the Trash.
    @MainActor func remove(_ app: CatalogApp, withSettings: Bool) async {
        guard activity[app.id] == nil, let url = installed[app.id] else { return }
        activity[app.id] = .quitting
        Log.info(.install, withSettings ? "Remove with settings" : "Remove, settings stay", app: app.id)
        guard await Installer.quit(app.bundleID, at: url) else {
            activity[app.id] = nil
            message = Installer.Problem.stillOpen(app.name).errorDescription
            Log.warning(.install, "Not removed: the app did not quit", app: app.id)
            return
        }
        activity[app.id] = .removing
        failures[app.id] = nil
        var trash = [url]
        if withSettings {
            // Settings and the cache; files the user made, such as Velieko's videos, stay where they are.
            let cache = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/\(app.name)", isDirectory: true)
            trash += [app.support, cache].filter { FileManager.default.fileExists(atPath: $0.path) }
        }
        do {
            _ = try await NSWorkspace.shared.recycle(trash)
            if withSettings { try? Installer.run("/usr/bin/defaults", ["delete", app.bundleID]) }
            message = L("%@ is in the Trash.", app.name)
            Log.info(.install, "Moved to the Trash", app: app.id)
        } catch {
            message = L("%@ could not be moved to the Trash.", app.name)
            Log.error(.install, "Could not move to the Trash", app: app.id, error: error)
        }
        activity[app.id] = nil
        scan()
    }
}
