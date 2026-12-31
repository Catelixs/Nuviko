import Foundation

/// Asks GitHub about releases. Without an account GitHub allows 60 questions an hour; an answer that did not
/// change since last time (304) does not count, so every answer is kept with its ETag.
enum GitHub {
    /// One reader for GitHub's dates, used again and again: making a new one for every date is about three times slower.
    /// `ISO8601DateFormatter` may be used from several threads at once.
    private static let isoDates = ISO8601DateFormatter()
    static func isoDate(_ text: String) -> Date? { isoDates.date(from: text) }

    struct Release: Equatable, Codable {
        let version: String
        let download: URL
        /// SHA-256 of the disk image, as GitHub calculated it.
        let digest: String
        let date: Date?
        let notes: String
        let page: URL?
        /// Of this disk image.
        let downloads: Int
        /// Of the disk image, in bytes.
        var size = 0
        var isPrerelease = false
    }

    /// For the overview: how a repository is doing.
    struct Stats: Equatable {
        var stars = 0
        /// Issues and pull requests that are still open.
        var openIssues = 0
        var releases = 0
        /// Of every disk image ever published.
        var downloads = 0
        /// Downloads the maker marked as their own, already taken off `downloads`.
        var mine = 0
        var lastPush: Date?
        /// Downloads of each published version, newest first.
        var versions: [VersionCount] = []
        /// Only with a token of someone who may push to the repository.
        var traffic: Traffic?
    }

    struct VersionCount: Equatable, Identifiable {
        let version: String
        let date: Date?
        let downloads: Int
        var id: String { version }
    }

    /// What GitHub itself counts about visits, for the last 14 days. Totals only: GitHub gives nothing about people.
    struct Traffic: Equatable {
        var views = 0, visitors = 0, clones = 0, cloners = 0
        var daily: [Day] = []
        /// Websites people came from, with how many people.
        var referrers: [(name: String, visitors: Int)] = []

        struct Day: Equatable, Identifiable {
            let date: Date
            let views: Int
            let visitors: Int
            var id: Date { date }
        }

        static func == (a: Traffic, b: Traffic) -> Bool {
            a.views == b.views && a.visitors == b.visitors && a.clones == b.clones && a.daily == b.daily && a.referrers.map(\.name) == b.referrers.map(\.name)
        }
    }

    enum Problem: Error { case offline, status(Int), limit(Date?) }

    /// A remembered answer. An empty tag means GitHub said "not found" (404): nothing published yet.
    private struct Entry: Codable { let tag: String; let data: Data }
    private static var cache: [String: Entry] = load()
    private static let lock = NSLock()
    private static var cacheFile: URL { AppInfo.support.appendingPathComponent("github-cache.json") }

    #if DEBUG
    /// Tests and demos give a folder with answers of their own, such as `repos/catelixs/Curviko/releases/latest.json`.
    static var testAnswers: URL? { ProcessInfo.processInfo.environment["NUVIKO_GITHUB"].map { URL(fileURLWithPath: $0, isDirectory: true) } }
    #endif

    private static func load() -> [String: Entry] {
        (try? JSONDecoder().decode([String: Entry].self, from: Data(contentsOf: cacheFile))) ?? [:]
    }

    private static func save() {
        let copy = lock.withLock { cache }
        try? FileManager.default.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
        try? JSONEncoder().encode(copy).write(to: cacheFile, options: .atomic)
    }

    /// Forgets every answer, so everything is asked again.
    static func clearCache() {
        lock.withLock { cache = [:] }
        try? FileManager.default.removeItem(at: cacheFile)
    }

    /// The answer, or nil when it does not exist (404).
    static func fetch(_ url: URL) async throws -> Data? {
        #if DEBUG
        if let testAnswers, url.host == "api.github.com" {
            // An empty "….fail" next to it: GitHub cannot be reached for this question.
            if FileManager.default.fileExists(atPath: testAnswers.appendingPathComponent(url.path + ".fail").path) { throw Problem.offline }
            return try? Data(contentsOf: testAnswers.appendingPathComponent(url.path + ".json"))
        }
        #endif
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Nuviko", forHTTPHeaderField: "User-Agent")
        // Only the dev build, only to GitHub's own address, and only over https.
        if AppInfo.isDeveloper, url.host == "api.github.com", url.scheme == "https", let token = GitHubToken.value {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let old = lock.withLock { cache[url.absoluteString] }
        if let old, !old.tag.isEmpty { request.setValue(old.tag, forHTTPHeaderField: "If-None-Match") }
        let data: Data, response: URLResponse
        do { (data, response) = try await URLSession.shared.data(for: request) } catch { throw Problem.offline }
        guard let http = response as? HTTPURLResponse else { throw Problem.offline }
        switch http.statusCode {
        case 200:
            if let tag = http.value(forHTTPHeaderField: "ETag") {
                lock.withLock { cache[url.absoluteString] = Entry(tag: tag, data: data) }
                save()
            }
            return data
        case 304: return old?.data
        case 404:
            if old.map({ !$0.tag.isEmpty || !$0.data.isEmpty }) ?? true {
                lock.withLock { cache[url.absoluteString] = Entry(tag: "", data: Data()) }
                save()
            }
            return nil
        // 403 is also "no access", for example a token without the right permission: only a break when GitHub says so.
        case 403 where http.value(forHTTPHeaderField: "X-RateLimit-Remaining") != "0" && http.value(forHTTPHeaderField: "Retry-After") == nil:
            throw Problem.status(403)
        case 403, 429:
            // During a break the last answer is still the best one there is.
            if let old { return old.tag.isEmpty ? nil : old.data }
            let reset = http.value(forHTTPHeaderField: "X-RateLimit-Reset").flatMap(Double.init).map { Date(timeIntervalSince1970: $0) }
            throw Problem.limit(reset)
        default: throw Problem.status(http.statusCode)
        }
    }

    /// A number out of an answer. Never below zero or so large that adding a few of them up could crash Nuviko.
    static func count(_ value: Any?) -> Int { min(max(value as? Int ?? 0, 0), 1_000_000_000_000) }

    private static func api(_ path: String) -> URL { URL(string: "https://api.github.com/repos/\(path)")! }

    /// The newest release with the disk image, nil when nothing was published yet.
    static func latest(_ repository: String, diskImage: String) async throws -> Release? {
        try await fetch(api("\(repository)/releases/latest")).flatMap { release(from: $0, diskImage: diskImage) }
    }

    static func release(from data: Data, diskImage: String) -> Release? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return release(json, diskImage: diskImage)
    }

    /// Only a release of the family on GitHub itself.
    static func isDownload(_ url: URL) -> Bool {
        #if DEBUG
        // Tests with answers of their own may let a download fail on this Mac.
        if testAnswers != nil, url.scheme == "https", url.host == "127.0.0.1" { return true }
        #endif
        let parts = url.path.split(separator: "/", omittingEmptySubsequences: false)
        return url.scheme == "https" && url.host?.lowercased() == "github.com" && url.user == nil && url.port == nil
            && parts.count > 5 && parts[1].lowercased() == "catelixs" && parts[3] == "releases" && parts[4] == "download" && !parts.contains("..")
    }

    private static func release(_ json: [String: Any], diskImage: String, needsDigest: Bool = true) -> Release? {
        guard let tag = json["tag_name"] as? String, json["draft"] as? Bool != true,
              let file = (json["assets"] as? [[String: Any]])?.first(where: { $0["name"] as? String == diskImage }),
              let url = (file["browser_download_url"] as? String).flatMap(URL.init), isDownload(url) else { return nil }
        let digest = (file["digest"] as? String).flatMap { $0.hasPrefix("sha256:") ? String($0.dropFirst(7)) : nil }
        if needsDigest && digest == nil { return nil }
        return Release(version: tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")), download: url, digest: digest ?? "",
                       date: (json["published_at"] as? String).flatMap { isoDate($0) },
                       notes: json["body"] as? String ?? "", page: (json["html_url"] as? String).flatMap(URL.init),
                       downloads: count(file["download_count"]), size: count(file["size"]), isPrerelease: json["prerelease"] as? Bool == true)
    }

    /// Every published version with the disk image, newest first. The same question as `stats`, so it is asked once.
    static func history(_ repository: String, diskImage: String) async throws -> [Release] {
        guard let data = try await fetch(api("\(repository)/releases?per_page=100")),
              let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        // Old releases can miss the fingerprint; they are shown, but Nuviko does not install them.
        return list.compactMap { release($0, diskImage: diskImage, needsDigest: false) }
    }

    static func stats(_ repository: String) async throws -> Stats {
        async let repo = fetch(api(repository))
        async let all = fetch(api("\(repository)/releases?per_page=100"))
        var stats = Stats()
        if let json = try await repo.flatMap({ try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }) {
            stats.stars = count(json["stargazers_count"])
            stats.openIssues = count(json["open_issues_count"])
            stats.lastPush = (json["pushed_at"] as? String).flatMap { isoDate($0) }
        }
        if let releases = try await all.flatMap({ try? JSONSerialization.jsonObject(with: $0) as? [[String: Any]] }) {
            let published = releases.filter { $0["draft"] as? Bool != true }
            func dmgs(_ release: [String: Any]) -> Int {
                (release["assets"] as? [[String: Any]] ?? []).filter { ($0["name"] as? String)?.hasSuffix(".dmg") == true }.reduce(0) { $0 + (count($1["download_count"])) }
            }
            stats.releases = published.count
            stats.downloads = published.reduce(0) { $0 + dmgs($1) }
            stats.versions = published.map { release in
                VersionCount(version: (release["tag_name"] as? String ?? "?").trimmingCharacters(in: CharacterSet(charactersIn: "vV ")),
                             date: (release["published_at"] as? String).flatMap { isoDate($0) }, downloads: dmgs(release))
            }
        }
        if AppInfo.isDeveloper, GitHubToken.value != nil { stats.traffic = try? await traffic(repository) }
        return stats
    }

    /// Needs a token with access to the repository; without one GitHub says no.
    static func traffic(_ repository: String) async throws -> Traffic? {
        async let views = fetch(api("\(repository)/traffic/views"))
        async let clones = fetch(api("\(repository)/traffic/clones"))
        async let referrers = fetch(api("\(repository)/traffic/popular/referrers"))
        func object(_ data: Data?) -> [String: Any]? { data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } }
        guard let seen = object(try await views) else { return nil }
        var traffic = Traffic(views: count(seen["count"]), visitors: count(seen["uniques"]))
        traffic.daily = (seen["views"] as? [[String: Any]] ?? []).compactMap { day in
            (day["timestamp"] as? String).flatMap { isoDate($0) }.map { Traffic.Day(date: $0, views: count(day["count"]), visitors: count(day["uniques"])) }
        }
        if let copied = object(try? await clones) { (traffic.clones, traffic.cloners) = (count(copied["count"]), count(copied["uniques"])) }
        if let data = try? await referrers, let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            traffic.referrers = list.prefix(8).map { (name: $0["referrer"] as? String ?? "?", visitors: count($0["uniques"])) }
        }
        return traffic
    }

    static func isNewer(_ a: String, than b: String) -> Bool { a.compare(b, options: .numeric) == .orderedDescending }
}
