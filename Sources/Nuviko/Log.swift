import AppKit

/// What Nuviko did, for the logs in Developer Mode and for diagnostic reports. It stays on this Mac and is never sent.
/// Paths in the home folder are written with "~", so a shared report does not show the name of the account.
final class Log: ObservableObject {
    static let shared = Log()

    enum Level: Int, Codable, CaseIterable, Comparable {
        case debug, info, warning, error, critical

        var name: String {
            switch self {
            case .debug: return "Debug"
            case .info: return "Info"
            case .warning: return "Warning"
            case .error: return "Error"
            case .critical: return "Critical"
            }
        }
        var symbol: String {
            switch self {
            case .debug: return "ant"
            case .info: return "info.circle"
            case .warning: return "exclamationmark.triangle"
            case .error: return "xmark.octagon"
            case .critical: return "bolt.trianglebadge.exclamationmark"
            }
        }
        static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
    }

    enum Category: String, Codable, CaseIterable {
        case app, install, update, integration

        var name: String {
            switch self {
            case .app: return L("Application")
            case .install: return L("Installation")
            case .update: return L("Updates")
            case .integration: return L("Integration")
            }
        }
    }

    struct Entry: Codable, Identifiable, Equatable {
        var id = UUID()
        let date: Date
        let level: Level
        let category: Category
        /// The id of an app of the family, when it is about one.
        let app: String?
        let message: String
        var detail: String?

        var line: String {
            let time = Log.stamp.string(from: date)
            return "\(time) [\(level.name.uppercased())] [\(category.rawValue)]\(app.map { " [\($0)]" } ?? "") \(message)\(detail.map { " — \($0)" } ?? "")"
        }
    }

    static let stamp: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return format
    }()

    @Published private(set) var entries: [Entry]
    private let limit = 2000
    private var saving: DispatchWorkItem?
    private var file: URL { AppInfo.support.appendingPathComponent("log.json") }

    private init() {
        entries = (try? JSONDecoder().decode([Entry].self, from: Data(contentsOf: AppInfo.support.appendingPathComponent("log.json")))) ?? []
    }

    /// Debug lines only when the makers asked for them.
    var keepsDebug: Bool { AppInfo.isDeveloper && AppSettings.shared.values.logsDebug }

    static func debug(_ category: Category, _ message: String, app: String? = nil) { shared.add(.debug, category, message, app: app) }
    static func info(_ category: Category, _ message: String, app: String? = nil) { shared.add(.info, category, message, app: app) }
    static func warning(_ category: Category, _ message: String, app: String? = nil, detail: String? = nil) { shared.add(.warning, category, message, app: app, detail: detail) }
    static func error(_ category: Category, _ message: String, app: String? = nil, detail: String? = nil) { shared.add(.error, category, message, app: app, detail: detail) }

    static func error(_ category: Category, _ message: String, app: String? = nil, error: Error) {
        shared.add(.error, category, message, app: app, detail: describe(error))
    }

    /// The technical side of an error, for the makers.
    static func describe(_ error: Error) -> String {
        let ns = error as NSError
        return mask("\(String(describing: error)) (\(ns.domain) \(ns.code))")
    }

    func add(_ level: Level, _ category: Category, _ message: String, app: String? = nil, detail: String? = nil) {
        let entry = Entry(date: Date(), level: level, category: category, app: app, message: Self.mask(message), detail: detail.map(Self.mask))
        let append = { [self] in
            if level == .debug && !keepsDebug { return }
            entries.append(entry)
            if entries.count > limit { entries.removeFirst(entries.count - limit) }
            saveSoon()
        }
        if Thread.isMainThread { append() } else { DispatchQueue.main.async(execute: append) }
    }

    func clear() {
        entries = []
        saveSoon()
    }

    /// Writes once things are quiet, so a busy moment does not write the file again and again.
    private func saveSoon() {
        saving?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saving = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    /// Also when Nuviko quits, so the last lines are not lost.
    func saveNow() {
        saving?.cancel()
        saving = nil
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? FileManager.default.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }

    /// The home folder as "~", so the account name stays out of logs and reports.
    static func mask(_ text: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let masked = text.replacingOccurrences(of: home, with: "~")
        // A short name could also be an ordinary word.
        return NSUserName().count >= 4 ? masked.replacingOccurrences(of: NSUserName(), with: "<user>") : masked
    }

    static func mask(_ url: URL) -> String { mask(url.path) }
}
