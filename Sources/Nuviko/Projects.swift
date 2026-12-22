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
    @Published private(set) var stats: [String: GitHub.Stats] = [:]
    @Published private(set) var isLoading = false
    @Published private(set) var problem: String?

    var folder: URL? { AppSettings.shared.values.projectsFolder.map { URL(fileURLWithPath: $0, isDirectory: true) } }

    @MainActor func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        problem = nil
        let apps = Hub.shared.apps, folder = folder
        async let found = Task.detached(priority: .utility) { folder.map { Self.scan($0, apps: apps) } ?? [:] }.value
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
        stats.merge(fresh) { $1 }
        DownloadHistory.shared.record(fresh.mapValues(\.downloads))
        local = await found
        isLoading = false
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
        Task { await refresh() }
    }
}

/// The number of downloads of each app, once a day, so the makers can see how it grows. GitHub only gives the total of
/// now; Nuviko with developer access writes it down itself. Only numbers, on this Mac.
final class DownloadHistory: ObservableObject {
    static let shared = DownloadHistory()

    /// "2026-12-22" → app id → total downloads that day.
    @Published private(set) var days: [String: [String: Int]]
    private var file: URL { AppInfo.support.appendingPathComponent("downloads.json") }

    private static let format: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        return format
    }()

    private init() {
        days = (try? JSONDecoder().decode([String: [String: Int]].self, from: Data(contentsOf: AppInfo.support.appendingPathComponent("downloads.json")))) ?? [:]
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
        func total(_ key: String) -> Int { app.map { days[key]?[$0] ?? 0 } ?? days[key]?.values.reduce(0, +) ?? 0 }
        return total(newest) - total(before)
    }

    /// The total of all apps on each day that was counted, oldest first.
    var totals: [(date: Date, downloads: Int)] {
        days.keys.sorted().compactMap { key in Self.format.date(from: key).map { ($0, days[key]?.values.reduce(0, +) ?? 0) } }
    }
}
