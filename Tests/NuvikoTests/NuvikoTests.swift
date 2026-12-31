import AppKit
import CryptoKit
import Testing
@testable import Nuviko

/// Works only in folders of its own, never with the real Applications folder or the user's settings.
@Suite("Nuviko", .serialized)
struct NuvikoTests {
    private let work: URL

    init() throws {
        // Before anything reads it.
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("nuviko-test-home-\(ProcessInfo.processInfo.processIdentifier)")
        setenv("NUVIKO_HOME", home.path, 1)
        try #require(AppInfo.support.path == home.path)
        work = FileManager.default.temporaryDirectory.appendingPathComponent("nuviko-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        setenv("NUVIKO_APPLICATIONS", work.appendingPathComponent("Applications").path, 1)
    }

    // MARK: Catalog

    private func entry(_ id: String, repository: String, bundleID: String, name: String? = nil) -> CatalogApp {
        CatalogApp(id: id, name: name ?? id.capitalized, bundleID: bundleID, repository: repository, slogan: ["en": "Hi"], summary: [:],
                   minimumSystem: "13.0", symbol: "star", colours: ["#000000"])
    }

    /// /break: a changed list on GitHub may not sneak in a second door to an existing app, or to Nuviko itself, by writing
    /// the same bundle ID in other letters, taking the name of another app (removing it "with settings" would empty that
    /// app's folder), or a repository that is no repository.
    @Test func theListCannotDisguiseAnExistingApp() {
        let sneaky = [
            entry("curviko2", repository: "catelixs/Other", bundleID: "io.github.catelixs.CURVIKO", name: "Cursors"),
            entry("me", repository: "catelixs/Other", bundleID: "io.github.catelixs.Nuviko", name: "Me"),
            entry("twin", repository: "catelixs/Other", bundleID: "io.github.catelixs.twin", name: "curviko"),
            entry("hub", repository: "catelixs/Other", bundleID: "io.github.catelixs.hub", name: "Nuviko"),
            entry("up", repository: "catelixs/..", bundleID: "io.github.catelixs.up", name: "Up"),
            entry("odd", repository: "catelixs/a?b", bundleID: "io.github.catelixs.odd", name: "Odd"),
            entry("empty", repository: "catelixs/Empty", bundleID: "io.github.catelixs.", name: "Empty"),
        ]
        for app in sneaky { #expect(!Catalog.merge([app]).contains { $0.id == app.id }, "\(app.id) came in") }
        #expect(Catalog.merge([entry("new", repository: "catelixs/New", bundleID: "io.github.catelixs.new", name: "New")]).contains { $0.id == "new" })
    }

    /// /break: numbers at and past every edge in a shared style file stay in range, and nothing becomes NaN.
    @Test func styleFileEdgesStayInRange() {
        for value in ["1e400", "-1e400", "1e308", "-0", "0", "\"NaN\"", "null", "999999999999999999999"] {
            let text = #"{"format":"nuviko-style","version":1,"style":{"name":"x","uiLook":{"corners":VALUE,"panels":VALUE,"pictures":VALUE}}}"#.replacingOccurrences(of: "VALUE", with: value)
            guard let style = SavedStyle.read(Data(text.utf8)) else { continue }
            let look = style.uiLook
            #expect(UILook.cornerRange.contains(look.corners) && (0...1).contains(look.panels) && UILook.pictureRange.contains(look.pictures), "\(value)")
        }
    }

    /// /menstest: a fast download told every small step, and each one drew the whole page again.
    @Test func aDownloadTellsEveryPercentOnce() {
        let watcher = Installer.Watcher()
        let told = (0...10_000).filter { watcher.isNew(Double($0) / 10_000) }.count
        #expect(told == 101)
        #expect(!watcher.isNew(1))
    }

    /// /menstest: five apps in a row; the message only named the last one.
    @Test func theWelcomeNamesEveryNewApp() {
        #expect(Hub.welcomeText(["Velieko"]).contains("Velieko"))
        let all = Hub.welcomeText(["Velieko", "Curviko", "Widiko"])
        #expect(["Velieko", "Curviko", "Widiko"].allSatisfy(all.contains))
    }

    /// /break: a size no file can have made Nuviko crash, when adding up "Install all" or working out the limit.
    @Test func impossibleSizesFromGitHubDoNotCrash() throws {
        for size in ["9223372036854775807", "-9223372036854775808", "-1", "1e30", "\"5\"", "null"] {
            let json = #"{"tag_name":"v1.0","assets":[{"name":"X.dmg","digest":"sha256:ab","size":SIZE,"download_count":SIZE,"browser_download_url":"https://github.com/catelixs/X/releases/download/v1.0/X.dmg"}]}"#
                .replacingOccurrences(of: "SIZE", with: size)
            guard let release = GitHub.release(from: Data(json.utf8), diskImage: "X.dmg") else { continue }
            #expect((0...1_000_000_000_000).contains(release.size) && (0...1_000_000_000_000).contains(release.downloads), "\(size)")
            #expect(Installer.maxBytes(release.size) > 0)
            #expect((0..<1000).reduce(0) { sum, _ in sum + release.size } >= 0)
        }
    }

    /// S-09: one app opens when it is ready; a few at the same time stay quiet, until the last one is done.
    @Test func onlyASingleNewAppOpens() {
        var new = NewInstalls()
        func finish(_ app: String) -> Bool { new.finish(app) }
        new.start("velieko")
        #expect(finish("velieko"))
        new.start("velieko"); new.start("curviko")
        #expect(!finish("curviko"))
        new.start("widiko")
        #expect(!finish("velieko"))
        #expect(!finish("widiko"), "the last of the group may not open either")
        new.start("dockiko")
        #expect(finish("dockiko"), "after the group it is as before")
        new.start("ikooniko", together: true)
        #expect(!finish("ikooniko"))
        #expect(!finish("unknown"))
    }

    /// /menstest: with the daily check off, the library said "Looking on GitHub…" forever.
    @Test @MainActor func nobodyLooksMeansNobodyLooks() {
        let hub = Hub.shared, was = AppSettings.shared.values.checksForUpdates
        defer { AppSettings.shared.change { $0.checksForUpdates = was } }
        let app = hub.apps[0]
        guard hub.lastCheck == nil, hub.releases[app.id] == nil else { return }
        AppSettings.shared.change { $0.checksForUpdates = false }
        #expect(hub.state(app) == .notChecked)
        AppSettings.shared.change { $0.checksForUpdates = true }
        #expect(hub.state(app) == .checking)
    }

    @Test func builtInAppsAreTrusted() {
        #expect(Catalog.builtIn.count == 5)
        #expect(Catalog.builtIn.allSatisfy { $0.isTrusted })
        #expect(Set(Catalog.builtIn.map(\.id)).count == Catalog.builtIn.count)
    }

    @Test func listFromGitHubCanOnlyAddAppsOfTheFamily() {
        let merged = Catalog.merge([
            entry("fakiko", repository: "catelixs/Fakiko", bundleID: "io.github.catelixs.fakiko"),
            entry("evil", repository: "someone/Evil", bundleID: "io.github.catelixs.evil"),
            entry("other", repository: "catelixs/Other", bundleID: "com.example.other"),
            entry("slash", repository: "catelixs/Slash", bundleID: "io.github.catelixs.slash", name: "../Slash"),
            entry("self", repository: "catelixs/Nuviko", bundleID: AppInfo.bundleID)
        ])
        #expect(merged.map(\.id) == Catalog.builtIn.map(\.id) + ["fakiko"])
    }

    @Test func listFromGitHubCannotRedirectAnApp() {
        var changed = entry("curviko", repository: "catelixs/Elsewhere", bundleID: "io.github.catelixs.elsewhere")
        changed.slogan = ["en": "New words"]
        let curviko = Catalog.merge([changed]).first { $0.id == "curviko" }
        #expect(curviko?.repository == "catelixs/Curviko")
        #expect(curviko?.bundleID == "io.github.catelixs.curviko")
        #expect(curviko?.slogan["en"] == "New words")
        // What the list leaves out stays as it was built in.
        #expect(curviko?.slogan["nl"] == "Maak je cursor van jezelf.")
        #expect(curviko?.minimumSystem == "14.0")
        #expect(curviko?.features["nl"]?.isEmpty == false)
    }

    @Test func hiddenAppsLeaveTheList() {
        var hidden = Catalog.builtIn[0]
        hidden.isHidden = true
        #expect(!Catalog.merge([hidden]).contains { $0.id == hidden.id })
    }

    @Test func damagedEntriesAreSkipped() throws {
        let json = #"{"apps": [{"id": "x"}, {"id": "dockiko", "name": "Dockiko", "bundleID": "io.github.catelixs.dockiko", "repository": "catelixs/Dockiko", "colours": 5}]}"#
        let apps = try #require(Catalog.decode(Data(json.utf8)))
        #expect(apps.map(\.id) == ["dockiko"])
        #expect(apps[0].colours == ["#6C6BFF", "#B04CF0"])
    }

    @Test func catalogFileInTheProjectIsValid() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("catalog.json")
        let apps = try #require(Catalog.decode(Data(contentsOf: file)))
        #expect(apps.allSatisfy { $0.isTrusted })
        #expect(Set(apps.map(\.id)).isSuperset(of: Catalog.builtIn.map(\.id)))
        for app in apps where Catalog.builtIn.contains(where: { $0.id == app.id }) {
            let built = Catalog.builtIn.first { $0.id == app.id }!
            #expect(app.bundleID == built.bundleID && app.repository == built.repository, "\(app.id)")
        }
    }

    // MARK: GitHub

    private func answer(tag: String = "v1.4.0", asset: String = "Curviko.dmg", digest: String = "sha256:abc", draft: Bool = false) -> Data {
        let json: [String: Any] = [
            "tag_name": tag, "draft": draft, "published_at": "2026-12-01T10:00:00Z", "body": "**New:** things", "html_url": "https://github.com/catelixs/Curviko/releases/tag/v1.4.0",
            "assets": [["name": "Curviko.dmg.sha256", "browser_download_url": "https://example.com/x", "digest": "sha256:000", "download_count": 1],
                       ["name": asset, "browser_download_url": "https://github.com/catelixs/Curviko/releases/download/v1.4.0/\(asset)", "digest": digest, "download_count": 42]]
        ]
        return try! JSONSerialization.data(withJSONObject: json)
    }

    @Test func readsARelease() throws {
        let release = try #require(GitHub.release(from: answer(), diskImage: "Curviko.dmg"))
        #expect(release.version == "1.4.0")
        #expect(release.digest == "abc")
        #expect(release.downloads == 42)
        #expect(release.date != nil)
        #expect(release.download.lastPathComponent == "Curviko.dmg")
    }

    @Test func refusesReleasesItCannotCheck() {
        #expect(GitHub.release(from: answer(asset: "Other.dmg"), diskImage: "Curviko.dmg") == nil)
        #expect(GitHub.release(from: answer(digest: "md5:abc"), diskImage: "Curviko.dmg") == nil)
        #expect(GitHub.release(from: answer(draft: true), diskImage: "Curviko.dmg") == nil)
        #expect(GitHub.release(from: Data("nonsense".utf8), diskImage: "Curviko.dmg") == nil)
    }

    @Test func comparesVersions() {
        #expect(GitHub.isNewer("1.10.0", than: "1.9.3"))
        #expect(GitHub.isNewer("0.2", than: "0.1.9"))
        #expect(!GitHub.isNewer("1.4.0", than: "1.4.0"))
        #expect(!GitHub.isNewer("1.3.3", than: "1.4.0"))
    }

    @Test func releaseNotesAreReadable() {
        #expect(String(ReleaseNotes.text("**Bold** text").characters) == "Bold text")
        #expect(!String(ReleaseNotes.text("   ").characters).isEmpty)
    }

    /// No loose marks such as "## New" or "> Beta"; a short text starts with the news itself.
    @Test func releaseNotesHaveNoLooseMarks() {
        let notes = "> **Beta:** still in beta.\r\n\r\n## New\r\n- **Fast:** quicker\n  - deeper\n---\n![picture](https://a.b/c.png)\n# 1.0 # best\n#nothashtag 3 > 2"
        #expect(String(ReleaseNotes.text(notes, short: true).characters) == "• Fast: quicker\n  • deeper\n#nothashtag 3 > 2")
        let full = String(ReleaseNotes.text(notes).characters)
        #expect(full.hasPrefix("Beta: still in beta.") && full.contains("\nNew\n") && !full.contains("##") && !full.contains("---") && !full.contains("picture"))
        #expect(!String(ReleaseNotes.text("## Only a heading", short: true).characters).isEmpty)
    }

    // MARK: Search

    /// Every setting ⌘F knows is still on its page, under that name.
    @Test func whatSearchFindsIsStillThere() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources/Nuviko")
        let files: [Tab: [String]] = [.settings: ["MainView", "Updater", "UpdateSettings"], .look: ["LookPage"]]
        for setting in Setting.all {
            let code = try (files[setting.tab] ?? []).map { try String(contentsOf: sources.appendingPathComponent($0 + ".swift"), encoding: .utf8) }.joined()
            let name = NSRegularExpression.escapedPattern(for: "L(\"\(setting.title)\")")
            #expect(code.range(of: "(Row|SettingsGroup|Heading|Amount|title: |spot)\\(?(title: )?" + name, options: .regularExpression) != nil, "\(setting.title)")
        }
        #expect(Set(Setting.all.map(\.id)).count == Setting.all.count)
    }

    @Test func searchFindsInBothLanguages() {
        func first(_ query: String) -> String? { Found.find(query, tabs: Tab.forEveryone, apps: Catalog.builtIn).first?.id }
        #expect(first("donker") == "look|Start with a theme" && first("DARK mode") == "look|Start with a theme")
        #expect(first("taal") == "settings|Language" && first("curv") == "app|curviko")
        #expect(first("automatisch bijwerken") == "settings|Install updates by itself")
        #expect(first("ronde hoeken") == "look|Round corners")
        #expect(Found.find("   ").isEmpty && Found.find("xyzzy", apps: Catalog.builtIn).isEmpty)
        #expect(Found.find(String(repeating: "a ", count: 100_000), apps: Catalog.builtIn).count < 100)
    }

    /// Arrows stay inside the list, Return goes there, Escape closes; other keys are for typing.
    @MainActor @Test func searchListensToTheKeys() {
        let search = Search()
        #expect(!search.handle(125))
        search.open()
        search.query = "a"
        #expect(search.isOpen && search.results.count > 2 && !search.handle(0))
        for _ in 0..<500 { _ = search.handle(125) }
        #expect(search.chosen == search.results.count - 1)
        for _ in 0..<500 { _ = search.handle(126) }
        #expect(search.chosen == 0)
        search.query = "xyzzy"
        #expect(search.handle(36) && search.isOpen)
        search.query = "taal"
        #expect(search.handle(36) && !search.isOpen && search.lit != nil && Navigation.shared.tab == .settings)
        search.open()
        #expect(search.query.isEmpty && search.handle(53) && !search.isOpen)
        #expect(Diagnostics.bytes(0).hasPrefix("0"))
    }

    @Test func tellsAboutAnUpdateOnce() {
        #expect(Updates.isUpdate(from: "0.4.0", to: "0.5.0", knowsNuviko: true))
        #expect(Updates.isUpdate(from: "", to: "0.5.0", knowsNuviko: true))
        #expect(!Updates.isUpdate(from: "", to: "0.5.0", knowsNuviko: false))
        #expect(!Updates.isUpdate(from: "0.5.0", to: "0.5.0", knowsNuviko: true))
        #expect(!Updates.isUpdate(from: "0.6.0", to: "0.5.0", knowsNuviko: true))
    }

    // MARK: Projects

    @Test func readsTheVersionFromEveryKindOfBuildScript() {
        #expect(Projects.version(in: "set -e\nVERSION=\"0.1.0\"\nBUILD=\"1\"") == "0.1.0")
        #expect(Projects.version(in: "  <key>CFBundleShortVersionString</key><string>1.4.0</string>") == "1.4.0")
        #expect(Projects.version(in: "  <key>CFBundleShortVersionString</key>\n  <string>1.3.3</string>") == "1.3.3")
        #expect(Projects.version(in: "echo nothing") == nil)
    }

    @Test func findsProjectsByBundleID() throws {
        let folder = work.appendingPathComponent("Projects/LiveWallpaper/Scripts", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "VERSION=\"2.0.0\"\n<string>io.github.catelixs.velieko</string>".write(to: folder.appendingPathComponent("build-app.sh"), atomically: true, encoding: .utf8)
        let found = Projects.scan(work.appendingPathComponent("Projects"), apps: Catalog.builtIn)
        #expect(found.keys.sorted() == ["velieko"])
        #expect(found["velieko"]?.version == "2.0.0")
        #expect(found["velieko"]?.changes == nil)
    }

    // MARK: Installing

    /// A tiny app that is signed like the apps of the family, in a disk image like theirs.
    private func diskImage(bundleID: String, version: String, name: String = "Testiko", filler: Int = 0) throws -> URL {
        let stage = work.appendingPathComponent("stage-\(UUID().uuidString)", isDirectory: true)
        let app = stage.appendingPathComponent("\(name).app/Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: app.appendingPathComponent("MacOS"), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: app.appendingPathComponent("MacOS/\(name)"))
        let info: NSDictionary = ["CFBundleIdentifier": bundleID, "CFBundleShortVersionString": version, "CFBundleExecutable": name, "CFBundlePackageType": "APPL", "CFBundleName": name]
        info.write(to: app.appendingPathComponent("Info.plist"), atomically: true)
        if filler > 0 {
            try FileManager.default.createDirectory(at: app.appendingPathComponent("Resources"), withIntermediateDirectories: true)
            try Data(count: filler).write(to: app.appendingPathComponent("Resources/filler"))
        }
        try Installer.run("/usr/bin/codesign", ["--force", "--sign", "-", stage.appendingPathComponent("\(name).app").path])
        try FileManager.default.createSymbolicLink(at: stage.appendingPathComponent("Applications"), withDestinationURL: URL(fileURLWithPath: "/Applications"))
        let image = work.appendingPathComponent("\(UUID().uuidString).dmg")
        try Installer.run("/usr/bin/hdiutil", ["create", "-volname", name, "-srcfolder", stage.path, "-fs", "HFS+", "-format", "UDZO", "-quiet", image.path])
        return image
    }

    private func scratch() throws -> URL {
        let folder = work.appendingPathComponent("work-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func installsAndUpdatesAnApp() throws {
        let id = "io.github.catelixs.testiko"
        let first = try Installer.place(image: diskImage(bundleID: id, version: "1.0.0"), name: "Testiko", bundleID: id, version: "1.0.0", replacing: nil, work: scratch())
        #expect(first.deletingLastPathComponent().path == Installer.destination.path)
        #expect(Installer.version(of: first) == "1.0.0")
        // No quarantine mark, so macOS opens it without its warning.
        #expect(getxattr(first.path, "com.apple.quarantine", nil, 0, 0, 0) < 0)

        let second = try Installer.place(image: diskImage(bundleID: id, version: "1.1.0"), name: "Testiko", bundleID: id, version: "1.1.0", replacing: first, work: scratch())
        #expect(second.path == first.path)
        #expect(Installer.version(of: second) == "1.1.0")
        #expect(try FileManager.default.contentsOfDirectory(atPath: Installer.destination.path).filter { $0.hasSuffix(".app") } == ["Testiko.app"])
    }

    @Test func refusesAnotherApp() throws {
        let image = try diskImage(bundleID: "io.github.catelixs.other", version: "1.0.0")
        #expect(throws: Installer.Problem.self) {
            try Installer.place(image: image, name: "Testiko", bundleID: "io.github.catelixs.testiko", version: "1.0.0", replacing: nil, work: try scratch())
        }
        #expect(!FileManager.default.fileExists(atPath: Installer.destination.appendingPathComponent("Testiko.app").path))
    }

    // MARK: Going back

    @Test func keepsThePreviousVersionAndPutsItBack() throws {
        let id = "io.github.catelixs.backiko"
        try? FileManager.default.removeItem(at: Installer.previousVersions)
        let first = try Installer.place(image: diskImage(bundleID: id, version: "2.0", name: "Backiko"), name: "Backiko", bundleID: id, version: "2.0", replacing: nil, work: scratch())
        #expect(Installer.previous("Backiko", besides: nil) == nil)
        _ = try Installer.place(image: diskImage(bundleID: id, version: "2.1", name: "Backiko"), name: "Backiko", bundleID: id, version: "2.1", replacing: first, work: scratch())
        #expect(Installer.previous("Backiko", besides: nil)?.version == "2.0")

        // Back to 2.0, and 2.1 is kept in its place, so it can go forward again.
        let back = try Installer.restorePrevious(name: "Backiko", bundleID: id, at: first)
        #expect(Installer.version(of: back) == "2.0")
        #expect(Installer.previous("Backiko", besides: nil)?.version == "2.1")
        #expect(try FileManager.default.contentsOfDirectory(atPath: Installer.previousVersions.path).filter { $0.hasPrefix("Backiko") }.count == 1)
        // The kept one is a zip, never an app that macOS could open by mistake.
        #expect(Installer.previous("Backiko", besides: nil)?.file.pathExtension == "zip")
        #expect(throws: Installer.Problem.self) { try Installer.restorePrevious(name: "Nothingiko", bundleID: "io.github.catelixs.nothingiko", at: first) }
    }

    /// The same version once more never pushes out the older one, versions that differ only in capitals are not thrown away
    /// together, and the version that is in use is never offered as the previous one.
    @Test func theKeptVersionIsReallyAnother() throws {
        let id = "io.github.catelixs.sameiko", files = FileManager.default
        try? files.removeItem(at: Installer.previousVersions)
        defer { try? files.removeItem(at: Installer.previousVersions) }
        var images: [String: URL] = [:]
        func put(_ version: String, over app: URL?) throws -> URL {
            let image = try images[version] ?? diskImage(bundleID: id, version: version, name: "Sameiko")
            images[version] = image
            return try Installer.place(image: image, name: "Sameiko", bundleID: id, version: version, replacing: app, work: scratch())
        }
        func kept() throws -> [String] { try files.contentsOfDirectory(atPath: Installer.previousVersions.path).sorted() }
        let app = try put("1.0", over: nil)
        _ = try put("2.0", over: app)
        _ = try put("2.0", over: app)
        #expect(try kept() == ["Sameiko 1.0.zip"])

        // Stopped right after keeping the version in use, with nothing older: there is no way back to offer.
        try files.moveItem(at: Installer.previousVersions.appendingPathComponent("Sameiko 1.0.zip"), to: Installer.previousVersions.appendingPathComponent("Sameiko 2.0.zip"))
        #expect(Installer.previous("Sameiko", besides: "2.0") == nil)
        try files.removeItem(at: Installer.previousVersions)

        _ = try put("2.0b", over: app)
        _ = try put("2.0B", over: app)
        #expect(Installer.previous("Sameiko", besides: "2.0B")?.version == "2.0b")
        _ = try Installer.restorePrevious(name: "Sameiko", bundleID: id, at: app)
        #expect(Installer.version(of: app) == "2.0b")
        #expect(try kept().count == 1)
        _ = try Installer.restorePrevious(name: "Sameiko", bundleID: id, at: app)
        #expect(Installer.version(of: app) == "2.0B")

        // A damaged copy: nothing changes, and the words say what is wrong.
        let copy = try #require(Installer.previous("Sameiko", besides: "2.0B")).file
        try Data("no zip".utf8).write(to: copy)
        do { _ = try Installer.restorePrevious(name: "Sameiko", bundleID: id, at: app); Issue.record("a damaged copy was put back") }
        catch { guard case Installer.Problem.keptDamaged = error else { Issue.record("\(error)"); return } }
        #expect(Installer.version(of: app) == "2.0B")
    }

    /// B-3: when the version of now cannot be kept, or the swap does not work, the app and the kept version stay as they are.
    @Test func theKeptVersionIsNeverLost() throws {
        let id = "io.github.catelixs.keepiko", files = FileManager.default
        try? files.removeItem(at: Installer.previousVersions)
        defer { try? files.removeItem(at: Installer.previousVersions) }
        let app = try Installer.place(image: diskImage(bundleID: id, version: "1.0", name: "Keepiko"), name: "Keepiko", bundleID: id, version: "1.0", replacing: nil, work: scratch())
        _ = try Installer.place(image: diskImage(bundleID: id, version: "2.0", name: "Keepiko"), name: "Keepiko", bundleID: id, version: "2.0", replacing: app, work: scratch())
        func check(_ why: Comment) throws {
            #expect(Installer.version(of: app) == "2.0", why)
            #expect(try files.contentsOfDirectory(atPath: Installer.previousVersions.path) == ["Keepiko 1.0.zip"], why)
        }
        try check("start")

        try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: Installer.previousVersions.path)
        #expect(throws: Installer.Problem.self) { try Installer.restorePrevious(name: "Keepiko", bundleID: id, at: app) }
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: Installer.previousVersions.path)
        try check("the version of now could not be kept")

        try files.setAttributes([.immutable: true], ofItemAtPath: app.path)
        defer { try? files.setAttributes([.immutable: false], ofItemAtPath: app.path) }
        #expect(throws: Installer.Problem.self) { try Installer.restorePrevious(name: "Keepiko", bundleID: id, at: app) }
        try check("the swap did not work")
        #expect(throws: Installer.Problem.self) { try Installer.place(image: diskImage(bundleID: id, version: "3.0", name: "Keepiko"), name: "Keepiko", bundleID: id, version: "3.0", replacing: app, work: scratch()) }
        try check("the update did not work")
        try files.setAttributes([.immutable: false], ofItemAtPath: app.path)

        // The copy of the version of now cannot get its name (here: a file in the way that cannot go). Then nothing changes.
        let inTheWay = Installer.previousVersions.appendingPathComponent("Keepiko 2.0.zip")
        try Data("old".utf8).write(to: inTheWay)
        try files.setAttributes([.immutable: true], ofItemAtPath: inTheWay.path)
        defer { try? files.setAttributes([.immutable: false], ofItemAtPath: inTheWay.path) }
        #expect(throws: Installer.Problem.self) { try Installer.restorePrevious(name: "Keepiko", bundleID: id, at: app) }
        #expect(Installer.version(of: app) == "2.0")
        try files.setAttributes([.immutable: false], ofItemAtPath: inTheWay.path)
        try files.removeItem(at: inTheWay)
        try check("the copy could not be kept")

        // Stopped halfway (a crash, the power): both versions are kept for a while, and the one that is not in use counts.
        try files.copyItem(at: Installer.previousVersions.appendingPathComponent("Keepiko 1.0.zip"), to: inTheWay)
        for (now, other) in [("1.0", "2.0"), ("2.0", "1.0")] { #expect(Installer.previous("Keepiko", besides: now)?.version == other) }
        Installer.tidy()
        #expect(try files.contentsOfDirectory(atPath: Installer.previousVersions.path).count == 2)
        // After that, going back works, and one is left.
        _ = try Installer.restorePrevious(name: "Keepiko", bundleID: id, at: app)
        #expect(Installer.version(of: app) == "1.0")
        #expect(try files.contentsOfDirectory(atPath: Installer.previousVersions.path) == ["Keepiko 2.0.zip"])
        _ = try Installer.restorePrevious(name: "Keepiko", bundleID: id, at: app)
        #expect(Installer.version(of: app) == "2.0")
    }

    /// /stresstest: on a full disk Nuviko said "The disk image does not contain the right app".
    @Test func aFullDiskIsCalledAFullDisk() throws {
        let small = work.appendingPathComponent("small.dmg"), disk = work.appendingPathComponent("small", isDirectory: true)
        try Installer.run("/usr/bin/hdiutil", ["create", "-size", "4m", "-fs", "HFS+", "-volname", "Small", "-quiet", small.path])
        try Installer.run("/usr/bin/hdiutil", ["attach", small.path, "-nobrowse", "-quiet", "-mountpoint", disk.path])
        defer { try? Installer.run("/usr/bin/hdiutil", ["detach", disk.path, "-force", "-quiet"]) }
        let id = "io.github.catelixs.testiko", app = disk.appendingPathComponent("Testiko.app")
        func put(_ image: URL) throws {
            let place = work.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
            _ = try Installer.place(image: image, name: "Testiko", bundleID: id, version: nil, replacing: app, work: place)
        }
        try put(diskImage(bundleID: id, version: "1.0"))
        #expect {
            try put(diskImage(bundleID: id, version: "2.0", filler: 6_000_000))
        } throws: { if case Installer.Problem.full = $0 { true } else { false } }
        #expect(Installer.version(of: app) == "1.0")
        #expect(Installer.isIntact(app))
    }

    /// /stresstest: a forced quit in the middle of installing left the download and its attached disk image behind.
    @Test func leftOversOfAStoppedInstallAreCleared() throws {
        let files = FileManager.default
        // A process that is over.
        let over = Process()
        over.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try over.run()
        over.waitUntilExit()
        let left = Installer.workFolder(of: over.processIdentifier), busy = Installer.workFolder(), other = Installer.workFolder(of: getppid())
        defer { for folder in [left, busy, other] { try? files.removeItem(at: folder) } }
        for folder in [left, busy, other] { try files.createDirectory(at: folder, withIntermediateDirectories: true) }
        let image = left.appendingPathComponent("Testiko.dmg"), disk = left.appendingPathComponent("disk", isDirectory: true)
        try files.moveItem(at: diskImage(bundleID: "io.github.catelixs.testiko", version: "1.0"), to: image)
        try Installer.run("/usr/bin/hdiutil", ["attach", image.path, "-nobrowse", "-readonly", "-noautoopen", "-quiet", "-mountpoint", disk.path])
        #expect(Installer.isMounted(disk))
        Installer.clearLeftOvers()
        #expect(!files.fileExists(atPath: left.path))
        // An install that is going on, of this process or another one, is left alone.
        #expect(files.fileExists(atPath: busy.path) && files.fileExists(atPath: other.path))
    }

    /// /break: the same checks as a download also hold for a kept version and for the disk image itself. A link that looks
    /// like the app is never put in Applications, and the kept version of "Curviko" is never the one of "Curviko Pro".
    @Test func linksAndLookAlikesAreNeverPutInPlace() throws {
        let id = "io.github.catelixs.linkiko"
        // A real, signed app somewhere else, and a link to it called Linkiko.app.
        let elsewhere = try scratch()
        let stage = try scratch()
        try Installer.run("/usr/bin/hdiutil", ["attach", try diskImage(bundleID: id, version: "1.0", name: "Linkiko").path, "-nobrowse", "-readonly", "-quiet", "-mountpoint", stage.appendingPathComponent("disk").path])
        try Installer.run("/usr/bin/ditto", [stage.appendingPathComponent("disk/Linkiko.app").path, elsewhere.appendingPathComponent("Linkiko.app").path])
        try Installer.run("/usr/bin/hdiutil", ["detach", stage.appendingPathComponent("disk").path, "-force", "-quiet"])
        let linked = try scratch()
        try FileManager.default.createSymbolicLink(at: linked.appendingPathComponent("Linkiko.app"), withDestinationURL: elsewhere.appendingPathComponent("Linkiko.app"))

        // On a disk image.
        let image = work.appendingPathComponent("\(UUID().uuidString).dmg")
        try Installer.run("/usr/bin/hdiutil", ["create", "-volname", "Linkiko", "-srcfolder", linked.path, "-fs", "HFS+", "-format", "UDZO", "-quiet", image.path])
        #expect(throws: Installer.Problem.self) { try Installer.place(image: image, name: "Linkiko", bundleID: id, version: "1.0", replacing: nil, work: try scratch()) }

        // As the kept version.
        let current = try Installer.place(image: diskImage(bundleID: id, version: "2.0", name: "Linkiko"), name: "Linkiko", bundleID: id, version: "2.0", replacing: nil, work: scratch())
        try FileManager.default.createDirectory(at: Installer.previousVersions, withIntermediateDirectories: true)
        let zip = Installer.previousVersions.appendingPathComponent("Linkiko 1.0.zip")
        try? FileManager.default.removeItem(at: zip)
        // zip -y keeps the link as a link (ditto would pack the app it points to).
        let packer = Process()
        packer.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        packer.currentDirectoryURL = linked
        packer.arguments = ["-q", "-y", zip.path, "Linkiko.app"]
        try packer.run(); packer.waitUntilExit()
        #expect(throws: Installer.Problem.self) { try Installer.restorePrevious(name: "Linkiko", bundleID: id, at: current) }
        let values = try current.resourceValues(forKeys: [.isSymbolicLinkKey])
        #expect(values.isSymbolicLink != true)
        try? FileManager.default.removeItem(at: zip)

        // A kept version of another app whose name starts the same.
        try Data().write(to: Installer.previousVersions.appendingPathComponent("Linkiko Pro 3.0.zip"))
        defer { try? FileManager.default.removeItem(at: Installer.previousVersions.appendingPathComponent("Linkiko Pro 3.0.zip")) }
        #expect(Installer.previous("Linkiko", besides: nil) == nil)
    }

    @Test func refusesAVersionThatCannotBeChecked() async {
        let release = GitHub.Release(version: "0.9", download: URL(string: "https://github.com/catelixs/Curviko/releases/download/v0.9/Curviko.dmg")!,
                                     digest: "", date: nil, notes: "", page: nil, downloads: 0)
        await #expect(throws: Installer.Problem.self) {
            _ = try await Installer.install(name: "Curviko", bundleID: "io.github.catelixs.curviko", release: release, replacing: nil)
        }
    }

    // MARK: Developer Mode

    @Test func logsNeverShowTheHomeFolder() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let masked = Log.mask("Could not open \(home)/Applications/Curviko.app")
        #expect(masked == "Could not open ~/Applications/Curviko.app")
        #expect(!masked.contains(home))
    }

    @Test func picturesOnlyComeFromGitHub() {
        var app = Catalog.builtIn[0]
        app.screenshots = ["en": ["https://raw.githubusercontent.com/catelixs/Velieko/main/a.png", "http://raw.githubusercontent.com/b.png",
                                  "https://example.com/c.png", "https://evilgithubusercontent.com.example.org/d.png"]]
        #expect(app.screenshotURLs.map(\.lastPathComponent) == ["a.png"])
    }

    @Test func sharpPicturesOfAnAppCanBeShown() {
        let svg = Data(#"<svg xmlns="http://www.w3.org/2000/svg" width="1280" height="540"><path d="M0 0h1280v540z" fill="red"/></svg>"#.utf8)
        #expect(WebPicturePhase.picture(svg, status: 200)?.size == NSSize(width: 1280, height: 540))
        #expect(WebPicturePhase.picture(svg, status: 404) == nil)
        #expect(WebPicturePhase.picture(Data("404: Not Found".utf8), status: 200) == nil)
        #expect(WebPicturePhase.picture(Data(), status: 200) == nil)
        for (wide, high) in [("1000000000", "1"), ("1", "100000"), ("0", "0"), ("-5", "5"), ("NaN", "3")] {
            let odd = Data("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(wide)\" height=\"\(high)\"><path d=\"M0 0h1v1z\"/></svg>".utf8)
            if let size = WebPicturePhase.picture(odd, status: 200)?.size { #expect((0.1...10).contains(size.width / size.height), "\(wide)×\(high)") }
        }
    }

    @Test func reduceTransparencyMakesTheWindowSolid() {
        for theme in UITheme.allCases {
            for dark in [true, false] {
                var values = Preferences()
                values.uiTheme = theme
                let usual = Style(values, dark: dark, mood: nil), solid = Style(values, dark: dark, mood: nil, solid: true)
                #expect(usual.isTranslucent == (theme == .blur), "\(theme)")
                #expect(!solid.isTranslucent && solid.colours.allSatisfy { $0.alphaComponent == 1 }, "\(theme)")
                #expect(solid.box == usual.box && solid.accent == usual.accent, "\(theme)")
            }
        }
    }

    /// The family style: text, explanations, notices and buttons can be read on every theme, light and dark.
    @Test func theCalmStyleCanBeReadOnEveryTheme() {
        func over(_ top: NSColor, _ below: NSColor) -> NSColor {
            let t = top.usingColorSpace(.sRGB)!, b = below.usingColorSpace(.sRGB)!, a = t.alphaComponent
            return NSColor(srgbRed: t.redComponent * a + b.redComponent * (1 - a), green: t.greenComponent * a + b.greenComponent * (1 - a), blue: t.blueComponent * a + b.blueComponent * (1 - a), alpha: 1)
        }
        func contrast(_ one: NSColor, _ two: NSColor) -> Double {
            let l = [one.brightnessForEye, two.brightnessForEye].sorted()
            return Double((l[1] + 0.05) / (l[0] + 0.05))
        }
        for theme in UITheme.allCases {
            for dark in [true, false] {
                var values = Preferences()
                values.uiTheme = theme
                let style = Style(values, dark: dark, mood: nil)
                for back in style.colours {
                    var card = over(style.box, back)
                    if style.tintsCards {
                        // The strongest tint of all apps.
                        for hex in FamilyColour.apps.values {
                            let app = FamilyColour.pair(light: hex, dark: hex).usingColorSpace(.sRGB)!.withAlphaComponent(dark ? 0.17 : 0.13), tinted = over(app, card)
                            #expect(contrast(FamilyColour.fixed(FamilyColour.quiet, dark: dark), tinted) >= 4.5, "tint \(dark)")
                        }
                        card = over(style.box, back)
                    }
                    for (name, colour) in [("quiet", FamilyColour.quiet), ("notice", FamilyColour.notice)] {
                        let c = contrast(FamilyColour.fixed(colour, dark: dark), card)
                        #expect(c >= 4.5, "\(name) \(theme) dark \(dark): \(c)")
                    }
                }
                let text = contrast(NSColor(style.onAccent), style.accent)
                #expect(text >= 4.5, "button \(theme) dark \(dark): \(text)")
            }
        }
    }

    @Test func everyReadyMadeColourHasAName() {
        for hex in UILook.colours { #expect(!UILook.name(of: hex).hasPrefix("#"), "\(hex)") }
        #expect(Set(UILook.colours.map { UILook.name(of: $0) }).count == UILook.colours.count)
    }

    @Test func everyAppHasItsTextsAndPictures() {
        for app in Catalog.builtIn {
            #expect(app.features["en"]?.count == app.features["nl"]?.count && app.features["en"]?.isEmpty == false, "\(app.name)")
            #expect(app.slogan["nl"] != nil && app.summary["nl"] != nil && !app.screenshotURLs.isEmpty, "\(app.name)")
        }
    }

    @Test func aPageIsThePageItselfAndNotTheAppThatWasOpen() {
        let navigation = Navigation()
        navigation.show(Catalog.builtIn[0]); #expect(navigation.detail == Catalog.builtIn[0].id)
        navigation.show(Tab.home); #expect(navigation.tab == .home && navigation.detail == nil)
    }

    /// Nuviko updates itself while another app is being installed: that one is finished before Nuviko stops.
    @Test @MainActor func nuvikoWaitsForOtherAppsBeforeItStops() async {
        var left = 3
        await Updates.othersAreDone { left -= 1; return left > 0 }
        #expect(left == 0)
        await Updates.othersAreDone { false }
    }

    /// The title of Home says the most important thing, also when a few things are true at once.
    @Test func theTitleOfHomeSaysHowThingsStand() {
        Translations.use("en")
        func title(_ change: (inout HomeStatus) -> Void) -> String { var status = HomeStatus(); change(&status); return status.title }
        #expect(title { _ in } == "Everything is up to date")
        #expect(title { $0.updates = ["Velieko"] } == "Velieko has an update")
        #expect(title { $0.updates = ["Velieko", "Widiko"]; $0.failed = true } == "2 updates are ready")
        #expect(title { $0.updates = ["Velieko"]; $0.busy = ["Velieko"] } == "Busy with Velieko…")
        #expect(title { $0.updates = ["Velieko"]; $0.isOnline = false } == "You are offline")
        #expect(title { $0.failed = true } == "GitHub could not be reached")
        // Never "up to date" when nobody looked.
        #expect(title { $0.wasChecked = false } == "Your apps" && title { $0.wasChecked = false; $0.isChecking = true } == "Looking for new versions…")
        #expect(title { $0.hasApps = false; $0.failed = true } == "Pick your first app")
        #expect(title { $0.isRenewing = true; $0.busy = ["Velieko"] } == "Nuviko is being updated")
    }

    @Test func theFirstNewsFitsOnOneLine() {
        #expect(ReleaseNotes.firstLine("> **Beta**\n\n## New\n- **Clock:** behind the hills\n- more") == "Clock: behind the hills")
        #expect(ReleaseNotes.firstLine("  \n") == nil && ReleaseNotes.firstLine("## Only a heading") == nil)
    }

    @Test func everyAppHasAPictureForWhoDoesNotHaveIt() {
        for app in Catalog.builtIn { #expect(AppIcons.preview(app).map { $0.size.width > $0.size.height * 2 } == true, "\(app.name)") }
    }

    @Test func everyAppSaysHowMuchRoomItTakes() throws {
        for app in Catalog.builtIn { #expect(app.expectedSize != nil, "\(app.name)") }
        // The list on GitHub can correct it, but nothing impossible gets on the screen.
        func size(_ megabytes: String) throws -> Int64? {
            let json = #"{"apps":[{"id":"velieko","name":"Velieko","bundleID":"io.github.catelixs.velieko","repository":"catelixs/Velieko","megabytes":"# + megabytes + "}]}"
            return Catalog.merge(try #require(Catalog.decode(Data(json.utf8)))).first { $0.id == "velieko" }?.expectedSize
        }
        let standard = Catalog.builtIn.first { $0.id == "velieko" }?.expectedSize
        #expect(try size("42") == 42_000_000)
        for wrong in ["-1", "0", "9223372036854775807", "\"big\"", "null"] { #expect(try size(wrong) == standard, "\(wrong)") }
    }


    @Test func peopleOnlySeeTheirOwnPages() {
        // The tests are not the dev build.
        #expect(!AppInfo.isDeveloper)
        #expect(Tab.visible == Tab.forEveryone)
        #expect(!Tab.visible.contains { $0.isForDevelopers })
    }

    @Test func checksAnInstalledApp() throws {
        let image = try diskImage(bundleID: "io.github.catelixs.testiko", version: "1.0")
        let place = try Installer.place(image: image, name: "Testiko", bundleID: "io.github.catelixs.testiko", version: "1.0", replacing: nil, work: try scratch())
        let app = entry("testiko", repository: "catelixs/Testiko", bundleID: "io.github.catelixs.testiko")
        let checks = Diagnostics.validate(app, at: place, release: nil)
        #expect(checks.first { $0.title == L("Right bundle ID") }?.passed == true)
        #expect(checks.first { $0.title == L("Signature is intact") }?.passed == true)
        #expect(checks.first { $0.title == L("No quarantine mark") }?.passed == true)
        // The test folder is not an Applications folder.
        #expect(checks.first { $0.title == L("In an Applications folder") }?.passed == false)
    }

    // MARK: Texts

    // MARK: Developer access and recovery

    @Test func requestCodesSurviveTyping() throws {
        let raw = Data((0..<12).map { UInt8($0 * 21 & 255) })
        #expect(Base32.decode(Base32.encode(raw)) == raw)
        let machine = Data(repeating: 7, count: 32)
        let code = DevAccess.request(machine: machine, nonce: "a1b2c3d4")
        #expect(code.hasPrefix("NVK-"))
        #expect(DevAccess.parse(code)?.prefix(8) == machine.prefix(8))
        #expect(DevAccess.parse(code.lowercased()) != nil)
        #expect(DevAccess.parse("NVK-ABCD") == nil)
        #expect(DevAccess.parse("hello") == nil)
    }

    @Test func onlyTheMakerCanUnlockAndOnlyForThatMac() throws {
        let key = Curve25519.Signing.PrivateKey()
        let mine = Data(repeating: 1, count: 32), other = Data(repeating: 2, count: 32)
        let request = DevAccess.request(machine: mine, nonce: "00112233")
        let code = try #require(DevAccess.sign(request: request, key: key))
        #expect(DevAccess.verify(request: request, code: code, key: key.publicKey, machine: mine))
        // Someone else's Mac, a request of someone else, a different key, a changed code.
        #expect(!DevAccess.verify(request: request, code: code, key: key.publicKey, machine: other))
        #expect(!DevAccess.verify(request: DevAccess.request(machine: mine, nonce: "99999999"), code: code, key: key.publicKey, machine: mine))
        #expect(!DevAccess.verify(request: request, code: code, key: Curve25519.Signing.PrivateKey().publicKey, machine: mine))
        var bytes = try #require(Data(base64Encoded: code))
        bytes[0] ^= 1
        #expect(!DevAccess.verify(request: request, code: bytes.base64EncodedString(), key: key.publicKey, machine: mine))
        #expect(!DevAccess.verify(request: request, code: "nonsense", key: key.publicKey, machine: mine))
        // Without the key in the app, the test build is never unlocked.
        #expect(!DevAccess.shared.isUnlocked)
    }

    @Test func aRecoveryFileOnlyOpensWithItsPassword() throws {
        var contents = Recovery.Contents()
        contents.made = Date(timeIntervalSince1970: 1_800_000_000)
        contents.files = ["settings.json": Data("{\"a\":1}".utf8)]
        contents.devKey = Curve25519.Signing.PrivateKey().rawRepresentation.base64EncodedString()
        contents.token = "github_pat_test"
        let sealed = try Recovery.seal(contents, password: "correct horse", rounds: 1000)
        #expect(try Recovery.open(sealed, password: "correct horse") == contents)
        #expect(!String(decoding: sealed, as: UTF8.self).contains("github_pat_test"))
        #expect(throws: Recovery.Problem.wrongPassword) { try Recovery.open(sealed, password: "wrong") }
        #expect(throws: Recovery.Problem.notARecoveryFile) { try Recovery.open(Data("{}".utf8), password: "correct horse") }
    }

    @Test func restoredFilesGoInPlaceAtTheNextStart() throws {
        let files = FileManager.default
        try files.createDirectory(at: Recovery.staging, withIntermediateDirectories: true)
        try Data("[1]".utf8).write(to: Recovery.staging.appendingPathComponent("downloads.json"))
        // Only the files of the list, nothing else that may have been put there.
        try Data("x".utf8).write(to: Recovery.staging.appendingPathComponent("evil.json"))
        try Data("old".utf8).write(to: AppInfo.support.appendingPathComponent("downloads.json"))
        Recovery.applyStaged()
        #expect(try Data(contentsOf: AppInfo.support.appendingPathComponent("downloads.json")) == Data("[1]".utf8))
        #expect(!files.fileExists(atPath: AppInfo.support.appendingPathComponent("evil.json").path))
        #expect(!files.fileExists(atPath: Recovery.staging.path))
        #expect(Recovery.justRestored)
        try? files.removeItem(at: AppInfo.support.appendingPathComponent("downloads.json"))
    }

    /// B-1: a file that cannot be put in place is not thrown away and not called restored; the next start does it.
    @Test func whatCannotBeRestoredWaitsForTheNextStart() throws {
        let files = FileManager.default, target = AppInfo.support.appendingPathComponent("history.json"), backup = AppInfo.support.appendingPathComponent("settings.backup.json")
        try files.createDirectory(at: Recovery.staging, withIntermediateDirectories: true)
        try Data("new".utf8).write(to: Recovery.staging.appendingPathComponent("history.json"))
        try Data("old".utf8).write(to: target)
        try Data("backup".utf8).write(to: backup)
        defer { for file in [target, backup, Recovery.staging] { try? files.removeItem(at: file) } }
        try files.setAttributes([.immutable: true], ofItemAtPath: target.path)
        Recovery.applyStaged()
        try files.setAttributes([.immutable: false], ofItemAtPath: target.path)
        #expect(!Recovery.justRestored && Recovery.isIncomplete)
        #expect(try String(contentsOf: target, encoding: .utf8) == "old")
        #expect(try String(contentsOf: Recovery.staging.appendingPathComponent("history.json"), encoding: .utf8) == "new")
        #expect(files.fileExists(atPath: backup.path))
        Recovery.applyStaged()
        #expect(Recovery.justRestored && !Recovery.isIncomplete)
        #expect(try String(contentsOf: target, encoding: .utf8) == "new")
        #expect(!files.fileExists(atPath: Recovery.staging.path))
    }

    /// B-2: a restore that stops halfway leaves the key alone and nothing for the next start; one that works keeps every old key.
    @Test func aHalfRestoreChangesNothingAndNoKeyIsLost() throws {
        let files = FileManager.default, keys = try scratch(), place = keys.appendingPathComponent("key")
        // Never the real key of the maker.
        setenv("NUVIKO_KEY", place.path, 1)
        defer { unsetenv("NUVIKO_KEY"); try? files.removeItem(at: Recovery.staging) }
        try #require(DevAccess.keyFile.path == place.path)
        func key() -> String { Curve25519.Signing.PrivateKey().rawRepresentation.base64EncodedString() }
        func now() throws -> String { try String(contentsOf: place, encoding: .utf8) }
        func others() throws -> [String] { try files.contentsOfDirectory(atPath: keys.path).filter { $0 != "key" }.map { try String(contentsOf: keys.appendingPathComponent($0), encoding: .utf8) } }
        let first = key()
        try Data(first.utf8).write(to: place)
        var contents = Recovery.Contents()
        contents.files = ["downloads.json": Data("[1]".utf8)]
        contents.devKey = key()

        try files.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
        try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: AppInfo.support.path)
        #expect(throws: (any Error).self) { try Recovery.restore(contents) }
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: AppInfo.support.path)
        #expect(try now() == first && others().isEmpty)

        // The old key cannot be copied: it stays, and the files do not wait for the next start either.
        try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: keys.path)
        #expect(throws: (any Error).self) { try Recovery.restore(contents) }
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: keys.path)
        #expect(try now() == first && others().isEmpty && !files.fileExists(atPath: Recovery.staging.path))

        // Two restores in the same minute: both old keys are still there.
        let second = contents.devKey!
        try Recovery.restore(contents)
        #expect(try now() == second && others() == [first])
        contents.devKey = key()
        try Recovery.restore(contents)
        #expect(try now() == contents.devKey && Set(others()) == [first, second])
        #expect(files.fileExists(atPath: Recovery.staging.appendingPathComponent("downloads.json").path))
    }

    // MARK: Your own arrangement and styles

    @Test func appsComeInYourOrderAndHiddenOnesStayOut() {
        let settings = AppSettings.shared, before = settings.values
        defer { settings.values = before }
        let ids = Hub.shared.apps.map(\.id)
        try? #require(ids.count >= 3)
        settings.change { $0.appOrder = [ids[2], "unknown", ids[0]]; $0.hiddenApps = [ids[1]] }
        #expect(Array(Hub.shared.ordered.map(\.id).prefix(3)) == [ids[2], ids[0], ids[1]])
        #expect(!Hub.shared.arranged.contains { $0.id == ids[1] })
        #expect(Hub.shared.ordered.count == ids.count)
        settings.change { $0.appOrder = []; $0.hiddenApps = [] }
        #expect(Hub.shared.arranged.map(\.id) == ids)
    }

    @Test func aSharedStyleOnlyBringsKnownValues() throws {
        var values = Preferences()
        values.uiTheme = .aurora
        values.uiLook.corners = 20
        let mine = SavedStyle(name: "Mine", from: values)
        let read = try #require(SavedStyle.read(try mine.file()))
        #expect(read.uiTheme == .aurora && read.uiLook.corners == 20 && read.name == "Mine")
        #expect(read.id != mine.id)
        // Made by someone else: strange colours, a name with a line break, numbers out of range.
        let strange = Data("""
        {"format":"nuviko-style","version":1,"style":{"name":"Hi\\nthere \(String(repeating: "x", count: 80))","uiTheme":"space",
         "uiLook":{"accent":"javascript:alert(1)","colour":"red","corners":9999}}}
        """.utf8)
        let other = try #require(SavedStyle.read(strange))
        #expect(other.uiLook.accent == UILook.theme && other.uiLook.colour == UILook().colour)
        #expect(other.uiLook.corners == UILook.cornerRange.upperBound)
        #expect(!other.name.contains("\n") && other.name.count <= SavedStyle.longestName)
        #expect(SavedStyle.read(Data("{}".utf8)) == nil)
        #expect(SavedStyle.read(Data(repeating: 32, count: 70_000)) == nil)
    }

    @Test func theProgressBarGoesAlongWithAStyle() throws {
        var values = Preferences()
        values.uiLook.progress.shape = .ring
        values.uiLook.progress.wavy = true
        values.uiLook.progress.fill = .gradient
        values.uiLook.progress.colour = "#FF00AA"
        values.uiLook.progress.colour2 = "#00AAFF"
        values.uiLook.progress.showsPercent = false
        let read = try #require(SavedStyle.read(try SavedStyle(name: "Waves", from: values).file()))
        #expect(read.uiLook.progress == values.uiLook.progress)
        // Someone else's file: an unknown shape, strange colours. The rest stays usable.
        let strange = Data("""
        {"format":"nuviko-style","version":1,"style":{"name":"Odd","uiTheme":"space",
         "uiLook":{"corners":10,"progress":{"shape":"rocket","fill":"gradient","colour":"url(x)","colour2":"red","motion":"pulse"}}}}
        """.utf8)
        let other = try #require(SavedStyle.read(strange))
        #expect(other.uiLook.progress.shape == .line && other.uiLook.progress.motion == .pulse && other.uiLook.progress.fill == .gradient)
        #expect(other.uiLook.progress.colour == ProgressLook().colour && other.uiLook.progress.colour2 == ProgressLook().colour2)
        #expect(other.uiLook.corners == 10)
        // From the first version of the bar: dots became shapes, rainbow the theme colour, stripes a shine.
        let first = try JSONDecoder().decode(ProgressLook.self, from: Data(#"{"shape":"dots","fill":"rainbow","motion":"stripes"}"#.utf8))
        #expect(first.shape == .shapes && first.pieces == .dots && first.fill == .theme && first.motion == .shine)
        // Settings from before the bar existed.
        let old = try JSONDecoder().decode(UILook.self, from: Data(#"{"corners":8}"#.utf8))
        #expect(old.progress == ProgressLook())
        #expect(UpdateBar.percent(0.426) == "43%" && UpdateBar.percent(2) == "100%")
        #expect(WaveLine(from: 0.5, to: 0.2).path(in: CGRect(x: 0, y: 0, width: 100, height: 10)).isEmpty)
    }

    @Test func markingOwnDownloadsTwiceCountsOnce() throws {
        // "These were all mine…" pressed ten times quickly: the downloads are left out once.
        let own = OwnDownloads(testing: [])
        var stats = GitHub.Stats()
        stats.downloads = 9
        stats.versions = [.init(version: "1.0", date: nil, downloads: 9)]
        for _ in 0..<10 { own.markAllAsMine(["curviko": stats]) }
        #expect(own.entries.count == 1)
        #expect(own.others(stats, app: "curviko").downloads == 0)
        // Two new downloads by others later: they count.
        stats.downloads = 11
        stats.versions = [.init(version: "1.0", date: nil, downloads: 11)]
        #expect(own.others(stats, app: "curviko").downloads == 2)
    }

    @Test func ownDownloadsAreLeftOut() throws {
        // Marked by hand on the 20th: the 12 downloads until then were all mine, also on the days before.
        // One install through Nuviko on the 22nd.
        let own = OwnDownloads(testing: [
            .init(app: "velieko", version: "1.0", day: "2026-12-20", count: 12, allBefore: true),
            .init(app: "velieko", version: "1.1", day: "2026-12-22", count: 1, allBefore: false),
        ])
        let history = DownloadHistory(testing: [
            "2026-12-18": ["velieko": 5], "2026-12-20": ["velieko": 12], "2026-12-21": ["velieko": 15], "2026-12-22": ["velieko": 17],
        ], own: own)
        // Others: 0, 0, 3, 4 (17 minus 12 minus my install).
        #expect(history.totals.map(\.downloads) == [0, 0, 3, 4])
        #expect(history.perDay("velieko").map(\.downloads) == [0, 3, 1])
        #expect(own.mine("velieko", version: "1.0", raw: 14) == 12)
        #expect(own.mine("velieko", version: "1.0", raw: 10) == 10)
        var stats = GitHub.Stats()
        stats.downloads = 20
        stats.versions = [.init(version: "1.1", date: nil, downloads: 4), .init(version: "1.0", date: nil, downloads: 16)]
        let others = own.others(stats, app: "velieko")
        #expect(others.downloads == 7 && others.mine == 13)
        #expect(others.versions.map(\.downloads) == [3, 4])
        #expect(own.others(stats, app: "curviko").downloads == 20)
    }

    @Test func growthNeverDropsAndOnlyCountsTotals() throws {
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.dateFormat = "yyyy-MM-dd"
        func ago(_ count: Int) -> String { day.string(from: Calendar.current.date(byAdding: .day, value: -count, to: Date())!) }
        // Curviko was not answered two days ago: it keeps its count instead of falling to zero.
        let history = DownloadHistory(testing: [ago(9): ["velieko": 10, "curviko": 5], ago(2): ["velieko": 12],
                                                ago(1): ["velieko": 15, "curviko": 8], ago(0): ["velieko": 14, "curviko": 9]])
        #expect(history.totals.map(\.downloads) == [15, 17, 23, 23])
        #expect(history.perDay(nil).map(\.downloads) == [2, 6, 0])
        #expect(history.perDay(nil).allSatisfy { $0.downloads >= 0 })
        #expect(history.added(within: 7) == 8)
        #expect(history.added("velieko", within: 7) == 4)
        // A count that went down (a release was removed) is never shown as a negative number.
        #expect(history.added("velieko", since: Calendar.current.date(byAdding: .day, value: -1, to: Date())!) == 0)
        #expect(history.added(within: 30) == nil)

        let utc = DateFormatter()
        utc.locale = Locale(identifier: "en_US_POSIX")
        utc.timeZone = TimeZone(identifier: "UTC")
        utc.dateFormat = "yyyy-MM-dd"
        let now = utc.date(from: "2026-12-23")!.addingTimeInterval(12 * 3600)
        let visits = TrafficHistory(testing: ["2026-12-23": ["velieko": 4, "curviko": 1], "2026-12-17": ["velieko": 3], "2026-12-16": ["velieko": 100]])
        #expect(visits.visitors(last: 7, now: now) == 8)
        #expect(visits.visitors("velieko", last: 7, now: now) == 7)
        #expect(visits.visitors("widiko", last: 7, now: now) == nil)
        #expect(visits.perDay("curviko").map(\.visitors) == [1])
    }

    /// The shared date reader reads GitHub's dates exactly like a new one did, also from several threads at once.
    /// The copies Nuviko compiles are exactly the ones in Shared/, the source for every app.
    @Test func theSharedFilesAreTheSameAsInShared() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let shared = root.appendingPathComponent("Shared")
        for name in try FileManager.default.contentsOfDirectory(atPath: shared.path) where name.hasSuffix(".swift") {
            // Nuviko only compiles the ones it uses itself (not NuvikoLink, the side of the other apps).
            let copy = root.appendingPathComponent("Sources/Nuviko/\(name)")
            guard FileManager.default.fileExists(atPath: copy.path) else { continue }
            #expect(try Data(contentsOf: copy) == Data(contentsOf: shared.appendingPathComponent(name)), "\(name) differs from Shared/")
        }
        #expect(NuvikoCoffee.page.absoluteString == "https://ko-fi.com/catelixs")
    }

    @Test func gitHubDatesReadTheSameWithOneReader() async {
        let samples = ["2026-12-23T14:29:24Z", "2025-01-01T00:00:00Z", "not a date", ""]
        for text in samples { #expect(GitHub.isoDate(text) == ISO8601DateFormatter().date(from: text)) }
        await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<200 { group.addTask { GitHub.isoDate("2026-12-23T14:29:24Z") == Date(timeIntervalSince1970: 1_798_036_164) } }
            for await same in group { #expect(same) }
        }
    }

    /// A damaged file is kept next to it, so the next save does not write over it; a second time replaces the copy.
    @Test func aDamagedFileIsKeptBeforeItIsWrittenOver() throws {
        let file = work.appendingPathComponent("settings.json")
        try Data("{broken".utf8).write(to: file)
        AppSettings.keepBroken(file)
        let copy = work.appendingPathComponent("settings (damaged).json")
        #expect(try String(contentsOf: copy, encoding: .utf8) == "{broken")
        try Data("{broken again".utf8).write(to: file)
        AppSettings.keepBroken(file)
        #expect(try String(contentsOf: copy, encoding: .utf8) == "{broken again")
        // A folder with that name goes aside, or nothing could ever be saved.
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        AppSettings.keepBroken(file)
        #expect(!FileManager.default.fileExists(atPath: file.path) && FileManager.default.fileExists(atPath: copy.path))
    }

    /// A folder called history.json (or any other file of Nuviko) blocked every save of it in silence.
    @Test func foldersInPlaceOfFilesGoAside() throws {
        let home = work.appendingPathComponent("folders", isDirectory: true), files = FileManager.default
        for name in Recovery.files + ["log.json", "waiting-styles.json"] {
            try files.createDirectory(at: home.appendingPathComponent(name), withIntermediateDirectories: true)
        }
        try files.removeItem(at: home.appendingPathComponent("links.json"))
        try Data("{}".utf8).write(to: home.appendingPathComponent("links.json"))
        Recovery.moveFoldersAside(in: home)
        #expect(files.fileExists(atPath: home.appendingPathComponent("links.json").path))
        #expect(!files.fileExists(atPath: home.appendingPathComponent("history.json").path) && files.fileExists(atPath: home.appendingPathComponent("history (damaged).json").path))
        #expect(!files.fileExists(atPath: home.appendingPathComponent("waiting-styles.json").path))
    }

    /// An app with an icon of its own (from Ikooniko) is still the real app; a changed one is not, icon or no icon.
    @Test func anIconOfYourOwnDoesNotMakeAnAppFake() throws {
        let app = try fakeCurviko("1.0", in: work.appendingPathComponent("icon", isDirectory: true))
        try Data("icon".utf8).write(to: app.appendingPathComponent("Icon\r"))
        try Installer.run("/usr/bin/xattr", ["-wx", "com.apple.FinderInfo", String(repeating: "00", count: 8) + "0400" + String(repeating: "00", count: 22), app.path])
        #expect((try? Installer.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path])) == nil)
        #expect(Installer.isIntact(app) && Hub.isGenuine(app, bundleID: "io.github.catelixs.curviko"))
        try Data("changed".utf8).write(to: app.appendingPathComponent("Contents/extra"))
        #expect(!Installer.isIntact(app))
    }

    /// An icon is no way around the check: whatever else changed, the app is refused.
    @Test func anIconHidesNoOtherChange() throws {
        let files = FileManager.default
        let changes: [(String, (URL) throws -> Void)] = [
            ("program", { try files.removeItem(at: $0.appendingPathComponent("Contents/MacOS/Curviko")); try files.copyItem(at: URL(fileURLWithPath: "/usr/bin/false"), to: $0.appendingPathComponent("Contents/MacOS/Curviko")) }),
            ("Info.plist", { app in
                let file = app.appendingPathComponent("Contents/Info.plist"), info = NSMutableDictionary(contentsOf: file)
                info?["CFBundleShortVersionString"] = "9.9"; info?.write(to: file, atomically: true)
            }),
            ("second program", { try files.copyItem(at: URL(fileURLWithPath: "/usr/bin/false"), to: $0.appendingPathComponent("Contents/MacOS/Icon\r")) }),
            ("link", { try files.createSymbolicLink(at: $0.appendingPathComponent("Contents/Resources"), withDestinationURL: URL(fileURLWithPath: "/tmp")) }),
            ("no signature", { try files.removeItem(at: $0.appendingPathComponent("Contents/_CodeSignature")) })
        ]
        for (name, change) in changes {
            let app = try fakeCurviko("1.0", in: work.appendingPathComponent("hide " + name, isDirectory: true))
            try Data("icon".utf8).write(to: app.appendingPathComponent("Icon\r"))
            try change(app)
            #expect(!Installer.isIntact(app), "\(name)")
        }
    }

    /// Notes and searches from outside with the oddest texts: no crash, no hang.
    @Test func oddNotesAndSearchesDoNoHarm() {
        let start = Date()
        for odd in ["%@ %d %n %s", String(repeating: "*", count: 20_000), String(repeating: "[a](", count: 3_000), String(repeating: "> ", count: 9_000), "\u{202E}txt.exe", "\0\0", "- ", "#", "**", "![", "<!--",
                    String(repeating: "🧑‍🧑‍🧒‍🧒", count: 2_000), String(repeating: "\n# x", count: 5_000)] {
            _ = ReleaseNotes.text(odd); _ = ReleaseNotes.text(odd, short: true)
            _ = Found.find(odd, tabs: Tab.forEveryone, apps: Catalog.builtIn)
        }
        #expect(Date().timeIntervalSince(start) < 5)
        // The version that ran last, from a damaged or strange settings file: at most one line too many about what is new.
        for (old, news) in [("", true), ("99.0", false), ("%@", true), ("0.4.0", true), ("0.5.0", false), ("0.5.0-beta", false)] {
            #expect(Updates.isUpdate(from: old, to: "0.5.0", knowsNuviko: true) == news, "\(old)")
        }
    }

    /// A picture that asks for far too much work is refused or drawn quickly, and never reads a file of this Mac.
    @Test func aNastyPictureDoesNoHarm() {
        var uses = "<g id=\"a0\"><path d=\"M0 0h9v9z\"/></g>"
        for i in 1...5 { uses += "<g id=\"a\(i)\">" + String(repeating: "<use href=\"#a\(i - 1)\"/>", count: 6) + "</g>" }
        let entities = "<!DOCTYPE svg [<!ENTITY a \"aaaaaaaaaa\"><!ENTITY b \"&a;&a;&a;&a;&a;&a;&a;&a;\"><!ENTITY c \"&b;&b;&b;&b;&b;&b;&b;&b;\"><!ENTITY f SYSTEM \"file:///etc/passwd\">]>"
        let start = Date()
        for svg in ["<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"100\"><defs>\(uses)</defs><use href=\"#a5\"/></svg>",
                    entities + "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"100\"><text>&c;&f;</text></svg>",
                    "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"100\"><use href=\"#x\" id=\"x\"/></svg>",
                    "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"100\"><image href=\"file:///etc/passwd\" width=\"9\" height=\"9\"/></svg>"] {
            guard let image = WebPicturePhase.picture(Data(svg.utf8), status: 200) else { continue }
            _ = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        }
        #expect(Date().timeIntervalSince(start) < 10)
    }

    /// A small signed Curviko, as in an Applications folder.
    private func fakeCurviko(_ version: String, in folder: URL) throws -> URL {
        let bundle = folder.appendingPathComponent("Curviko.app"), contents = bundle.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents.appendingPathComponent("MacOS"), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: contents.appendingPathComponent("MacOS/Curviko"))
        let info: NSDictionary = ["CFBundleIdentifier": "io.github.catelixs.curviko", "CFBundleShortVersionString": version,
                                  "CFBundleExecutable": "Curviko", "CFBundlePackageType": "APPL", "CFBundleName": "Curviko"]
        info.write(to: contents.appendingPathComponent("Info.plist"), atomically: true)
        try Installer.run("/usr/bin/codesign", ["--force", "--sign", "-", bundle.path])
        return bundle
    }

    /// Stopped halfway (a crash, the power): no half files stay, and a kept version that was put aside comes back.
    @Test func leftoversAreTidiedAtTheStart() throws {
        let files = FileManager.default, folder = Installer.previousVersions
        try? files.removeItem(at: folder)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: folder) }
        for name in ["Curviko 1.0.zip.restoring", "Curviko 2.0.zip.part", "Widiko 0.2.0.zip"] { try Data(name.utf8).write(to: folder.appendingPathComponent(name)) }
        Installer.tidy()
        #expect(try files.contentsOfDirectory(atPath: folder.path).sorted() == ["Curviko 1.0.zip", "Widiko 0.2.0.zip"])
    }

    /// Opened straight from the download macOS shows a hidden path: that is no reason to eject the disk Nuviko runs from.
    @Test func aCopyFromTheDownloadIsRecognised() {
        #expect(AppInfo.isDownload("/Volumes/Nuviko/Nuviko.app"))
        #expect(AppInfo.isDownload("/private/var/folders/ab/cd/T/AppTranslocation/1234/d/Nuviko.app"))
        #expect(!AppInfo.isDownload("/Applications/Nuviko.app"))
    }

    /// B-11: "Try again" after an older version did not work tries that version again, not the newest one.
    @MainActor @Test func tryAgainKeepsTheChosenVersion() async throws {
        let current = try fakeCurviko("1.6.0", in: work.appendingPathComponent("Applications", isDirectory: true))
        let hub = Hub.shared
        hub.scan()
        let curviko = try #require(hub.apps.first { $0.id == "curviko" })
        try #require(hub.installed["curviko"] != nil && NuvikoOnline.shared.isOnline)
        // Without a fingerprint it stops before anything is downloaded.
        let older = GitHub.Release(version: "1.5.2", download: URL(string: "https://github.com/catelixs/Curviko/releases/download/v1.5.2/Curviko.dmg")!,
                                   digest: "", date: nil, notes: "", page: nil, downloads: 0)
        let lines = hub.history.count
        await hub.install(curviko, version: older)
        #expect(hub.failures["curviko"] != nil)
        await hub.tryAgain(curviko)
        #expect(hub.history.count == lines + 2)
        #expect(hub.history.first?.to == "1.5.2" && hub.history.first?.succeeded == false)
    }

    /// B-8: with answers of before, but none now, Nuviko does not say that everything is up to date.
    @MainActor @Test func noAnswerIsNotUpToDate() async throws {
        let answers = try scratch(), folder = answers.appendingPathComponent("repos/catelixs/Curviko/releases", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try answer().write(to: folder.appendingPathComponent("latest.json"))
        setenv("NUVIKO_GITHUB", answers.path, 1)
        defer { unsetenv("NUVIKO_GITHUB") }
        let hub = Hub.shared
        await hub.check(quietly: true)
        #expect(hub.releases["curviko"]?.version == "1.4.0" && !hub.lastCheckFailed)
        try Data().write(to: folder.appendingPathComponent("latest.fail"))
        await hub.check(quietly: true)
        #expect(hub.releases["curviko"]?.version == "1.4.0" && hub.lastCheckFailed)
    }

    /// B-5 and B-6: the id is a file name, and only GitHub's own address may give pictures.
    @Test func theListCannotPointOutsideNuvikosFolder() {
        for id in ["../../evil", "a/b", "..", "", "x\u{0}y"] {
            #expect(!entry(id, repository: "catelixs/New", bundleID: "io.github.catelixs.new", name: "New").isTrusted, "\(id)")
        }
        for link in ["https://evilgithubusercontent.com/a.png", "http://raw.githubusercontent.com/a.png", "https://githubusercontent.com.example.org/a.png"] {
            #expect(!CatalogApp.isPicture(URL(string: link)!), "\(link)")
        }
        #expect(CatalogApp.isPicture(URL(string: "https://raw.githubusercontent.com/catelixs/Velieko/main/a.png")!))
    }

    /// A download only comes from a release of the family, and a new app cannot look like another one with invisible letters.
    @Test func downloadsAndNamesOnlyFromTheFamily() {
        let good = "https://github.com/catelixs/Curviko/releases/download/v1.4.0/Curviko.dmg"
        #expect(GitHub.isDownload(URL(string: good)!))
        for bad in ["http://github.com/catelixs/Curviko/releases/download/v1/a.dmg", "https://github.com.evil.example/catelixs/Curviko/releases/download/v1/a.dmg",
                    "https://catelixs@evil.example/catelixs/Curviko/releases/download/v1/a.dmg", "https://github.com/someone/Curviko/releases/download/v1/a.dmg",
                    "https://github.com:8443/catelixs/Curviko/releases/download/v1/a.dmg", "https://github.com/catelixs/../evil/releases/download/v1/a.dmg",
                    "https://github.com/catelixs/%2e%2e/releases/download/v1/a.dmg", "https://github.com/catelixs/Curviko/raw/main/a.dmg", "file:///tmp/a.dmg"] {
            #expect(!GitHub.isDownload(URL(string: bad)!), "\(bad)")
        }
        for name in ["Curviko\u{200b}", "Сurviko", "Curviko ", "Cur\u{0}viko", "Cur\nviko", "", ".New", "a/b", String(repeating: "a", count: 300)] {
            #expect(!entry("new", repository: "catelixs/New", bundleID: "io.github.catelixs.new", name: name).isTrusted, "\(name.debugDescription)")
        }
    }

    /// B-7: a style for a closed app is still there after Nuviko started again, and only a known one.
    @Test func aWaitingStyleSurvivesARestart() throws {
        let file = AppInfo.support.appendingPathComponent("waiting-styles.json"), id = "io.github.catelixs.curviko"
        defer { try? FileManager.default.removeItem(at: file) }
        Links().wait(.space, for: id)
        #expect(Links().waiting == [id: "space"])
        Links().wait(nil, for: id)
        #expect(Links().waiting.isEmpty && !FileManager.default.fileExists(atPath: file.path))
        try Data(#"{"a":"space","b":"rm -rf"}"#.utf8).write(to: file)
        #expect(Links().waiting == ["a": "space"])
    }

    /// B-4: without an icon in the menu bar Nuviko never goes on unseen: it finishes and quits.
    @Test func closingTheWindowNeverLeavesAnInvisibleNuviko() {
        #expect(AppDelegate.afterClosing(showsIcon: true, isBusy: true) == .stay)
        #expect(AppDelegate.afterClosing(showsIcon: true, isBusy: false) == .stay)
        #expect(AppDelegate.afterClosing(showsIcon: false, isBusy: true) == .finishFirst)
        #expect(AppDelegate.afterClosing(showsIcon: false, isBusy: false) == .quit)
    }

    /// B-12: another project folder shows right away, also just after a refresh.
    @MainActor @Test func anotherProjectFolderShowsRightAway() async throws {
        func folder(_ version: String) throws -> URL {
            let folder = try scratch(), scripts = folder.appendingPathComponent("Curviko/Scripts", isDirectory: true)
            try FileManager.default.createDirectory(at: scripts, withIntermediateDirectories: true)
            try Data("VERSION=\"\(version)\"\nio.github.catelixs.curviko".utf8).write(to: scripts.appendingPathComponent("build-app.sh"))
            return folder
        }
        let projects = Projects.shared, before = AppSettings.shared.values.projectsFolder
        defer { AppSettings.shared.change { $0.projectsFolder = before } }
        for version in ["1.0", "2.0"] {
            let path = try folder(version).path
            AppSettings.shared.change { $0.projectsFolder = path }
            await projects.look()
            #expect(projects.local["curviko"]?.version == version)
        }
    }

    /// B-13: after an update the icon is read again, only for that app.
    @Test func anUpdatedAppGetsItsNewIcon() throws {
        let app = try fakeCurviko("1.0", in: try scratch()), curviko = Catalog.builtIn[1], other = Catalog.builtIn[0]
        let icon = AppIcons.image(curviko, installed: app), kept = AppIcons.image(other, installed: app)
        #expect(icon != nil && AppIcons.image(curviko, installed: app) === icon)
        AppIcons.forget("curviko")
        #expect(AppIcons.image(curviko, installed: app) !== icon)
        #expect(AppIcons.image(other, installed: app) === kept)
    }

    /// "Put it back" pressed 10 times at once: one swap, one line in the history, the app is the kept version, and the
    /// version it had is kept in its place.
    @MainActor @Test func puttingBackTenTimesAtOnceSwapsOnce() async throws {
        let applications = work.appendingPathComponent("Applications", isDirectory: true)
        let current = try fakeCurviko("1.6.0", in: applications)
        try? FileManager.default.removeItem(at: Installer.previousVersions)
        try FileManager.default.createDirectory(at: Installer.previousVersions, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: Installer.previousVersions) }
        let old = try fakeCurviko("1.5.2", in: try scratch())
        try Installer.run("/usr/bin/ditto", ["-c", "-k", "--keepParent", old.path, Installer.previousVersions.appendingPathComponent("Curviko 1.5.2.zip").path])

        let hub = Hub.shared
        hub.scan()
        let curviko = try #require(hub.apps.first { $0.id == "curviko" })
        try #require(hub.installed["curviko"] != nil)
        let lines = hub.history.count
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<10 { group.addTask { await hub.restorePrevious(curviko) } }
        }
        #expect(hub.history.count == lines + 1)
        #expect(hub.history.first?.from == "1.6.0" && hub.history.first?.to == "1.5.2" && hub.history.first?.succeeded == true)
        #expect(NSDictionary(contentsOf: current.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"] as? String == "1.5.2")
        #expect(Installer.previous("Curviko", besides: nil)?.version == "1.6.0")
        AppSettings.shared.change { $0.held["curviko"] = nil }
    }

    /// Switching to Nuviko 20 times quickly asks Spotlight at most twice: once now, once more at the end. Only reads.
    @MainActor @Test func manyLooksElsewhereAskSpotlightOnlyOnce() async throws {
        let applications = ProcessInfo.processInfo.environment["NUVIKO_APPLICATIONS"]
        unsetenv("NUVIKO_APPLICATIONS")
        defer { if let applications { setenv("NUVIKO_APPLICATIONS", applications, 1) } }
        let hub = Hub.shared, before = Hub.searches
        for _ in 0..<20 { hub.lookElsewhere() }
        for _ in 0..<100 where Hub.searches < before + 2 { try await Task.sleep(nanoseconds: 50_000_000) }
        try await Task.sleep(nanoseconds: 300_000_000)
        #expect(Hub.searches - before == 2)
    }

    /// Only a real, intact copy with the right bundle ID may be moved: not a link, not an app that only says it is Curviko,
    /// not one that was changed after signing.
    @Test func onlyAGenuineCopyIsMoved() throws {
        func app(_ bundleID: String, in folder: URL) throws -> URL {
            let bundle = folder.appendingPathComponent("Curviko.app")
            let contents = bundle.appendingPathComponent("Contents", isDirectory: true)
            try FileManager.default.createDirectory(at: contents.appendingPathComponent("MacOS"), withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: contents.appendingPathComponent("MacOS/Curviko"))
            let info: NSDictionary = ["CFBundleIdentifier": bundleID, "CFBundleShortVersionString": "1.0", "CFBundleExecutable": "Curviko", "CFBundlePackageType": "APPL"]
            info.write(to: contents.appendingPathComponent("Info.plist"), atomically: true)
            try Installer.run("/usr/bin/codesign", ["--force", "--sign", "-", bundle.path])
            return bundle
        }
        let id = "io.github.catelixs.curviko"
        let genuine = try app(id, in: try scratch())
        #expect(Hub.isGenuine(genuine, bundleID: id))
        #expect(!Hub.isGenuine(try app("com.example.other", in: try scratch()), bundleID: id))
        let link = try scratch().appendingPathComponent("Curviko.app")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: genuine)
        #expect(!Hub.isGenuine(link, bundleID: id))
        let changed = try app(id, in: try scratch())
        try Data("echo hi".utf8).write(to: changed.appendingPathComponent("Contents/MacOS/Curviko"))
        #expect(!Hub.isGenuine(changed, bundleID: id))
        #expect(!Hub.isGenuine(try scratch().appendingPathComponent("Missing.app"), bundleID: id))
    }

    /// A forgotten download counts; a project of the maker deeper in Documents, a hidden folder or an app inside an app do not.
    @Test func copiesElsewhereAreOnlyForgottenDownloads() {
        let home = "/Users/emma"
        #expect(Hub.elsewhereFolder(of: "/Users/emma/Downloads/Curviko.app", home: home) == "Downloads")
        #expect(Hub.elsewhereFolder(of: "/Users/emma/Downloads/Curviko 1.2/Curviko.app", home: home) == "Downloads")
        #expect(Hub.elsewhereFolder(of: "/Users/emma/Desktop/Widiko.app", home: home) == "Desktop")
        #expect(Hub.elsewhereFolder(of: "/Users/emma/Documents/Velieko.app", home: home) == "Documents")
        #expect(Hub.elsewhereFolder(of: "/Users/emma/Documents/Apps/Curviko/Curviko.app", home: home) == nil)
        #expect(Hub.elsewhereFolder(of: "/Users/emma/Downloads/.hidden/Curviko.app", home: home) == nil)
        #expect(Hub.elsewhereFolder(of: "/Users/emma/Downloads/Nuviko.app/Contents/Curviko.app", home: home) == nil)
        #expect(Hub.elsewhereFolder(of: "/Users/emma/Downloads/Curviko.dmg", home: home) == nil)
        #expect(Hub.elsewhereFolder(of: "/Applications/Curviko.app", home: home) == nil)
        #expect(Hub.elsewhereFolder(of: "/Users/emmaX/Downloads/Curviko.app", home: home) == nil)
    }

    @Test func everyTextHasADutchTranslation() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources/Nuviko")
        var texts = Set<String>()
        for file in try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil) where file.pathExtension == "swift" && file.lastPathComponent != "Localization.swift" {
            let code = try String(contentsOf: file, encoding: .utf8)
            for match in code.matches(of: #/\bL\("((?:[^"\\]|\\.)*)"/#) { texts.insert(String(match.1)) }
        }
        #expect(texts.count > 100)
        for text in texts { #expect(Translations.dutch[text] != nil, "\(text)") }
        for (english, dutch) in Translations.dutch {
            #expect(texts.contains(english), "Not used: \(english)")
            #expect(english.matches(of: #/%[@d]/#).map { String($0.0) } == dutch.matches(of: #/%[@d]/#).map { String($0.0) }, "\(english)")
        }
    }

    /// A picture in another language falls back to the English one at the same place, so the lists must be as long.
    @Test func translatedPicturesLineUpWithTheEnglishOnes() {
        for app in Catalog.builtIn {
            guard let english = app.screenshots["en"] else { continue }
            for (language, list) in app.screenshots where language != "en" {
                #expect(list.count == english.count, "\(app.name) \(language)")
            }
        }
    }

    /// Going back is counted from the moment a version is no longer the newest, and never below zero.
    @Test func goingBackCountsOnlyNewDownloadsOfOlderVersions() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("going-back-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: file) }
        func stats(_ counts: [(String, Int)]) -> GitHub.Stats {
            var s = GitHub.Stats(); s.versions = counts.map { GitHub.VersionCount(version: $0.0, date: nil, downloads: $0.1) }; return s
        }
        let back = GoingBack(file: file)
        back.record(["a": stats([("1.1", 5), ("1.0", 40)])])
        #expect(back.count("a", stats([("1.1", 5), ("1.0", 40)])) == 0)
        #expect(back.count("a", stats([("1.1", 9), ("1.0", 43)])) == 3)
        // A new version: 1.1 becomes old from here on.
        let later = stats([("1.2", 1), ("1.1", 9), ("1.0", 43)])
        back.record(["a": later])
        #expect(back.count("a", stats([("1.2", 2), ("1.1", 11), ("1.0", 43)])) == 5)
        // Saved and read again.
        #expect(GoingBack(file: file).count("a", stats([("1.2", 2), ("1.1", 11), ("1.0", 43)])) == 5)
        // Fewer than before (own downloads taken off later) never gives a negative number.
        #expect(back.count("a", stats([("1.2", 2), ("1.1", 0), ("1.0", 0)])) == 0)
    }

    @Test func onlyTheLeftOverNuvikoDiskIsEjected() throws {
        func disk(id: String = "io.github.catelixs.nuviko", link: String? = "/Applications", extra: String? = nil) throws -> URL {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("disk-\(UUID().uuidString)")
            let contents = root.appendingPathComponent("Nuviko.app/Contents")
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            try (["CFBundleIdentifier": id, "CFBundleExecutable": "Nuviko"] as NSDictionary).write(to: contents.appendingPathComponent("Info.plist"))
            if let link { try FileManager.default.createSymbolicLink(atPath: root.appendingPathComponent("Applications").path, withDestinationPath: link) }
            if let extra { try Data("x".utf8).write(to: root.appendingPathComponent(extra)) }
            return root
        }
        #expect(InstallerDisk.isLeftOver(try disk()))
        // Another app, no link to Applications, or more on the disk than Nuviko: never ejected.
        #expect(!InstallerDisk.isLeftOver(try disk(id: "io.github.catelixs.velieko")))
        #expect(!InstallerDisk.isLeftOver(try disk(link: nil)))
        #expect(!InstallerDisk.isLeftOver(try disk(link: "/tmp")))
        #expect(!InstallerDisk.isLeftOver(try disk(extra: "My photos.zip")))
    }
}
