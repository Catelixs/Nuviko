import AppKit

/// For the makers: the source of each app on this Mac, found in the projects folder, and how it is doing on GitHub.
final class Projects: ObservableObject {
    static let shared = Projects()

    struct Local: Equatable {
        let folder: URL
        /// As in Scripts/build-app.sh.
        let version: String?
        /// Files that were changed but not committed; nil without git.
        let changes: Int?
        /// Commits that are not on GitHub yet.
        let unpushed: Int?
        let lastCommit: Date?
    }

    @Published private(set) var local: [String: Local] = [:]
    /// As GitHub counts it, with the maker's own downloads.
    @Published private(set) var raw: [String: GitHub.Stats] = [:]
    /// Without the downloads the maker marked as their own.
    var stats: [String: GitHub.Stats] { Dictionary(uniqueKeysWithValues: raw.map { ($0.key, OwnDownloads.shared.others($0.value, app: $0.key)) }) }
    @Published private(set) var isLoading = false
    @Published private(set) var problem: String?

    var folder: URL? { AppSettings.shared.values.projectsFolder.map { URL(fileURLWithPath: $0, isDirectory: true) } }

    private var lastRefresh: Date?

    @MainActor func refresh() async {
        guard !isLoading else { return }
        // "Refresh" pressed again and again: each time is ten questions to GitHub, so a fresh answer is used again.
        if problem == nil, !raw.isEmpty, let last = lastRefresh, Date().timeIntervalSince(last) < Hub.coolDown, Date() >= last { return }
        isLoading = true
        problem = nil
        let apps = Hub.shared.apps
        async let scanned: Void = look()
        var fresh: [String: GitHub.Stats] = [:]
        await withTaskGroup(of: (String, GitHub.Stats?, GitHub.Problem?).self) { group in
            for app in apps {
                group.addTask {
                    do { return (app.id, try await GitHub.stats(app.repository), nil) } catch { return (app.id, nil, error as? GitHub.Problem) }
                }
            }
            for await (id, result, error) in group {
                if let result { fresh[id] = result }
                if case .limit(let reset)? = error {
                    problem = reset.map { L("GitHub wants a break until %@.", $0.time) } ?? L("GitHub wants a short break.")
                } else if error != nil, problem == nil {
                    problem = L("Could not ask GitHub. Are you online?")
                }
            }
        }
        raw.merge(fresh) { $1 }
        lastRefresh = Date()
        DownloadHistory.shared.record(fresh.mapValues(\.downloads))
        GoingBack.shared.record(stats)
        TrafficHistory.shared.record(fresh.compactMapValues(\.traffic))
        await scanned
        isLoading = false
    }

    /// Looks in the project folder; without GitHub, so it may always be done again.
    @MainActor func look() async {
        let apps = Hub.shared.apps, folder = folder
        let found = await Task.detached(priority: .utility) { folder.map { Self.scan($0, apps: apps) } ?? [:] }.value
        // Another folder was chosen meanwhile: that one has its own look.
        if folder == self.folder { local = found }
    }

    /// Looks one level deep for folders with Scripts/build-app.sh that builds one of the apps.
    static func scan(_ folder: URL, apps: [CatalogApp]) -> [String: Local] {
        var result: [String: Local] = [:]
        let folders = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)) ?? []
        for project in [folder] + folders {
            guard let script = try? String(contentsOf: project.appendingPathComponent("Scripts/build-app.sh"), encoding: .utf8),
                  let app = apps.first(where: { script.contains($0.bundleID) }), result[app.id] == nil else { continue }
            let git = FileManager.default.fileExists(atPath: project.appendingPathComponent(".git").path)
            result[app.id] = Local(
                folder: project, version: version(in: script),
                changes: git ? output(project, ["status", "--porcelain"]).map { $0.split(separator: "\n").count } : nil,
                unpushed: git ? output(project, ["rev-list", "--count", "@{u}..HEAD"]).flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) } : nil,
                lastCommit: git ? output(project, ["log", "-1", "--format=%ct"]).flatMap { Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) }.map { Date(timeIntervalSince1970: $0) } : nil)
        }
        return result
    }

    /// `VERSION="1.2.0"`, or the version written straight into Info.plist.
    static func version(in script: String) -> String? {
        if let match = script.firstMatch(of: #/(?m)^\s*VERSION="?([0-9][0-9A-Za-z.\-]*)"?/#) { return String(match.1) }
        if let match = script.firstMatch(of: #/CFBundleShortVersionString</key>\s*<string>([0-9][0-9A-Za-z.\-]*)</string>/#) { return String(match.1) }
        return nil
    }

    private static func output(_ folder: URL, _ arguments: [String]) -> String? {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-C", folder.path] + arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? String(data: data, encoding: .utf8) : nil
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = L("Choose")
        panel.message = L("Choose the folder with the projects of your apps")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        AppSettings.shared.change { $0.projectsFolder = url.path }
        Task { await look(); await refresh() }
    }
}

/// The number of downloads of each app, once a day, so the makers can see how it grows. GitHub only gives the total of
/// now; Nuviko with developer access writes it down itself. Only numbers, on this Mac.
final class DownloadHistory: ObservableObject {
    static let shared = DownloadHistory()

    /// "2026-12-22" → app id → total downloads that day.
    /// As GitHub counts it; the maker's own downloads are taken off when it is read.
    @Published private(set) var days: [String: [String: Int]]
    private let own: OwnDownloads
    private var file: URL { AppInfo.support.appendingPathComponent("downloads.json") }

    private static let format: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        return format
    }()

    private init() {
        days = (try? JSONDecoder().decode([String: [String: Int]].self, from: Data(contentsOf: AppInfo.support.appendingPathComponent("downloads.json")))) ?? [:]
        own = .shared
    }

    /// For the tests: counts that are never saved.
    init(testing days: [String: [String: Int]], own: OwnDownloads = OwnDownloads(testing: [])) {
        self.days = days
        self.own = own
    }

    func record(_ totals: [String: Int]) {
        guard !totals.isEmpty else { return }
        let today = Self.format.string(from: Date())
        days[today, default: [:]].merge(totals) { $1 }
        // A little more than a year is plenty.
        if days.count > 400 { for key in days.keys.sorted().prefix(days.count - 400) { days[key] = nil } }
        try? FileManager.default.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
        try? JSONEncoder().encode(days).write(to: file, options: .atomic)
    }

    /// How many were added in the last `days` days, compared with the newest count from before. Nil when there is no
    /// count that old yet.
    func added(_ app: String? = nil, within count: Int) -> Int? {
        let keys = days.keys.sorted()
        guard let newest = keys.last, let start = Calendar.current.date(byAdding: .day, value: -count, to: Date()) else { return nil }
        guard let before = keys.last(where: { $0 <= Self.format.string(from: start) }) else { return nil }
        return max(0, total(app, newest) - total(app, before))
    }

    /// Downloads added since a moment, for example since a version came out. Nil when there is no count from before it.
    func added(_ app: String?, since date: Date) -> Int? {
        let keys = days.keys.sorted(), mark = Self.format.string(from: date)
        guard let newest = keys.last, let before = keys.last(where: { $0 <= mark }), before != newest else { return nil }
        return max(0, total(app, newest) - total(app, before))
    }

    /// Downloads added on each counted day, compared with the count before it, oldest first. A day that was skipped
    /// gives its downloads to the next day that was counted.
    func perDay(_ app: String?) -> [(date: Date, downloads: Int)] {
        let keys = days.keys.sorted()
        return zip(keys, keys.dropFirst()).compactMap { before, key in
            Self.format.date(from: key).map { ($0, max(0, total(app, key) - total(app, before))) }
        }
    }

    /// The total on a day. An app GitHub did not answer for that day keeps its last count, so the total never drops
    /// just because one question failed.
    private func total(_ app: String?, _ key: String) -> Int {
        if let app { return count(app, key) }
        return Set(days.values.flatMap(\.keys)).reduce(0) { $0 + count($1, key) }
    }

    private func count(_ app: String, _ key: String) -> Int {
        let raw = days[key]?[app] ?? days.keys.filter { $0 < key }.sorted().last { days[$0]?[app] != nil }.flatMap { days[$0]?[app] } ?? 0
        return raw - own.mine(app, day: key, raw: raw)
    }

    /// The total of all apps on each day that was counted, oldest first.
    var totals: [(date: Date, downloads: Int)] {
        days.keys.sorted().compactMap { key in Self.format.date(from: key).map { ($0, total(nil, key)) } }
    }
}

/// Visitors of each repository per day. GitHub only keeps 14 days; Nuviko with a token writes them down, so you can look
/// further back. Only numbers per day, on this Mac: GitHub tells nobody who the visitors are.
final class TrafficHistory: ObservableObject {
    static let shared = TrafficHistory()

    /// "2026-12-22" (UTC, as GitHub counts) → app id → visitors that day.
    @Published private(set) var days: [String: [String: Int]]
    private static var file: URL { AppInfo.support.appendingPathComponent("visitors.json") }

    private static let format: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "UTC")
        format.dateFormat = "yyyy-MM-dd"
        return format
    }()

    private init() {
        days = (try? JSONDecoder().decode([String: [String: Int]].self, from: Data(contentsOf: Self.file))) ?? [:]
    }

    /// For the tests: counts that are never saved.
    init(testing days: [String: [String: Int]]) { self.days = days }

    func record(_ traffic: [String: GitHub.Traffic]) {
        var changed = false
        for (app, counted) in traffic {
            for day in counted.daily {
                let key = Self.format.string(from: day.date)
                if days[key]?[app] != day.visitors { days[key, default: [:]][app] = max(0, day.visitors); changed = true }
            }
        }
        guard changed else { return }
        if days.count > 400 { for key in days.keys.sorted().prefix(days.count - 400) { days[key] = nil } }
        try? FileManager.default.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
        try? JSONEncoder().encode(days).write(to: Self.file, options: .atomic)
    }

    /// Visitors in the last `count` days, today included. People who came on two days count twice. Nil without counts.
    func visitors(_ app: String? = nil, last count: Int, now: Date = Date()) -> Int? {
        guard let start = Calendar.current.date(byAdding: .day, value: -(count - 1), to: now) else { return nil }
        let first = Self.format.string(from: start)
        let keys = days.keys.filter { $0 >= first && (app == nil || days[$0]?[app!] != nil) }
        guard !keys.isEmpty else { return nil }
        return keys.reduce(0) { sum, key in sum + (app.map { days[key]?[$0] ?? 0 } ?? days[key]?.values.reduce(0, +) ?? 0) }
    }

    /// Visitors on each counted day, oldest first.
    func perDay(_ app: String?) -> [(date: Date, visitors: Int)] {
        days.keys.sorted().compactMap { key in
            guard let date = Self.format.date(from: key) else { return nil }
            if let app { return days[key]?[app].map { (date, $0) } }
            return (date, days[key]?.values.reduce(0, +) ?? 0)
        }
    }
}

/// The maker's own downloads, so the counts show only other people. GitHub counts every download and cannot tell who
/// did it; Nuviko only knows what happened on this Mac. Only with developer access, only numbers, only on this Mac.
final class OwnDownloads: ObservableObject {
    static let shared = OwnDownloads()

    struct Entry: Codable, Equatable {
        var app: String
        var version: String
        /// "2026-12-23"
        var day: String
        var count: Int
        /// Marked by hand: every download until that day was the maker's own, also on the days before it.
        var allBefore: Bool
    }

    @Published private(set) var entries: [Entry]
    private let saves: Bool
    private static var file: URL { AppInfo.support.appendingPathComponent("own-downloads.json") }
    private static let format: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        return format
    }()

    private init() {
        entries = (try? JSONDecoder().decode([Entry].self, from: Data(contentsOf: Self.file))) ?? []
        saves = true
    }

    /// For the tests: entries that are never saved.
    init(testing entries: [Entry]) {
        self.entries = entries
        saves = false
    }

    var isEmpty: Bool { entries.isEmpty }

    /// Nuviko downloaded a version on this Mac, for the maker.
    func note(_ app: String, version: String, on date: Date = Date()) {
        guard AppInfo.isDeveloper else { return }
        entries.append(Entry(app: app, version: version, day: Self.format.string(from: date), count: 1, allBefore: false))
        save()
    }

    /// Everything GitHub counts now was the maker's own: tests, installs, updates.
    func markAllAsMine(_ raw: [String: GitHub.Stats], on date: Date = Date()) {
        let day = Self.format.string(from: date)
        for (app, stats) in raw {
            for version in stats.versions {
                let more = version.downloads - mine(app, version: version.version, raw: version.downloads)
                if more > 0 { entries.append(Entry(app: app, version: version.version, day: day, count: more, allBefore: true)) }
            }
        }
        save()
    }

    /// Counts every download again.
    func forget() {
        entries = []
        save()
    }

    /// How many of the downloads of one version were the maker's own.
    func mine(_ app: String, version: String, raw: Int) -> Int {
        min(raw, entries.filter { $0.app == app && $0.version == version }.reduce(0) { $0 + $1.count })
    }

    /// How many of the downloads of an app until a day were the maker's own. Marked by hand counts for the days before
    /// too: until then everything was the maker's own.
    func mine(_ app: String, day: String, raw: Int) -> Int {
        let own = entries.filter { $0.app == app && ($0.allBefore || $0.day <= day) }.reduce(0) { $0 + $1.count }
        return min(raw, own)
    }

    /// The counts of GitHub without the maker's own downloads.
    func others(_ stats: GitHub.Stats, app: String) -> GitHub.Stats {
        guard !entries.isEmpty else { return stats }
        var result = stats
        result.versions = stats.versions.map {
            GitHub.VersionCount(version: $0.version, date: $0.date, downloads: $0.downloads - mine(app, version: $0.version, raw: $0.downloads))
        }
        result.mine = stats.downloads - result.versions.reduce(0) { $0 + $1.downloads }
        result.downloads -= result.mine
        return result
    }

    private func save() {
        // Every count on screen changes with it.
        Projects.shared.objectWillChange.send()
        DownloadHistory.shared.objectWillChange.send()
        guard saves else { return }
        try? FileManager.default.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
        if entries.isEmpty { try? FileManager.default.removeItem(at: Self.file) }
        else { try? JSONEncoder().encode(entries).write(to: Self.file, options: .atomic) }
    }
}


/// How often an older version is downloaded while a newer one is out: a sign that people go back after an update.
/// Only GitHub's own totals per version; nothing about people, and nothing is sent anywhere. Going back with
/// "Put it back" needs no download, so that is not in it. Kept in going-back.json.
final class GoingBack: ObservableObject {
    static let shared = GoingBack()

    /// Per app and version: the downloads of that version when it stopped being the newest.
    @Published private(set) var baseline: [String: [String: Int]]
    private let file: URL

    init(file: URL = AppInfo.support.appendingPathComponent("going-back.json")) {
        self.file = file
        baseline = (try? JSONDecoder().decode([String: [String: Int]].self, from: Data(contentsOf: file))) ?? [:]
    }

    /// The first time a version is seen as not the newest, its count so far is the starting point.
    func record(_ stats: [String: GitHub.Stats]) {
        var changed = false
        for (app, stat) in stats {
            for version in stat.versions.dropFirst() where baseline[app]?[version.version] == nil {
                baseline[app, default: [:]][version.version] = version.downloads
                changed = true
            }
        }
        guard changed else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(baseline).write(to: file, options: .atomic)
        } catch { Log.warning(.app, "Could not save going-back.json", detail: Log.describe(error)) }
    }

    /// Downloads of older versions since a newer one came out.
    func count(_ app: String, _ stat: GitHub.Stats?) -> Int {
        guard let stat else { return 0 }
        return stat.versions.dropFirst().reduce(0) { sum, version in
            sum + max(0, version.downloads - (baseline[app]?[version.version] ?? version.downloads))
        }
    }

    /// Per older version, for a closer look.
    func perVersion(_ app: String, _ stat: GitHub.Stats?) -> [(version: String, count: Int)] {
        guard let stat else { return [] }
        return stat.versions.dropFirst().compactMap { version in
            let n = max(0, version.downloads - (baseline[app]?[version.version] ?? version.downloads))
            return n > 0 ? (version.version, n) : nil
        }
    }
}
