import AppKit
import SwiftUI

/// One app of the family, as Nuviko knows it.
struct CatalogApp: Codable, Identifiable, Equatable {
    /// Never changes; also the name of its icon in Resources/Icons.
    var id: String
    var name: String
    var bundleID: String
    /// "owner/name" on GitHub. The disk image of a release is called "<name>.dmg".
    var repository: String
    /// The slogan and what it does, per language ("en", "nl").
    var slogan: [String: String] = [:]
    var summary: [String: String] = [:]
    /// The oldest macOS it runs on, such as "13.0".
    var minimumSystem = "13.0"
    /// Shown when there is no picture of the app.
    var symbol = "app.fill"
    var colours = ["#6C6BFF", "#B04CF0"]
    /// What it can do, a few short lines per language.
    var features: [String: [String]] = [:]
    /// Pictures of the window per language, only from GitHub itself.
    var screenshots: [String: [String]] = [:]
    /// A picture for apps that are newer than this Nuviko.
    var iconURL: String?
    /// About how much room it takes once installed, in MB. Rounded, and the list on GitHub can correct it.
    var megabytes: Int?
    /// Taken out of the list, for apps that stopped.
    var isHidden = false

    var diskImage: String { "\(name).dmg" }
    var page: URL { URL(string: "https://github.com/\(repository)")! }
    var issuesPage: URL { URL(string: "https://github.com/\(repository)/issues")! }
    /// "Report a problem": the choice between the forms (a problem or an idea), or an empty report without forms.
    var newIssuePage: URL { URL(string: "https://github.com/\(repository)/issues/new/choose")! }
    var releasesPage: URL { URL(string: "https://github.com/\(repository)/releases")! }
    /// Where the app keeps its settings, in the same way in every app of the family.
    var support: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/\(name)", isDirectory: true) }

    /// Only apps of the family, so a changed list on GitHub can never install something else.
    var isTrusted: Bool {
        let parts = repository.split(separator: "/", omittingEmptySubsequences: false), id = bundleID.lowercased()
        // Plain names only: no "..", no "?" or "#" that would change the address on GitHub. Bundle IDs count in any letters, as macOS does.
        func isPlain(_ text: Substring) -> Bool { !text.isEmpty && text != "." && text != ".." && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "-_.".contains($0)) } }
        // The id is also the name of a file with its picture.
        return isPlain(Substring(self.id)) && parts.count == 2 && parts[0].lowercased() == "catelixs" && isPlain(parts[1])
            && id.hasPrefix("io.github.catelixs.") && isPlain(Substring(id.dropFirst("io.github.catelixs.".count))) && !id.hasPrefix(AppInfo.bundleID.lowercased())
            // A name is also a file and a folder: no slash or dot at the start, no invisible letters or look-alikes.
            && (1...40).contains(name.count) && !name.hasPrefix(".") && !name.hasPrefix(" ") && !name.hasSuffix(" ")
            && name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || " -_.".contains($0)) }
    }

    var runsOnThisMac: Bool {
        let parts = minimumSystem.split(separator: ".").compactMap { Int($0) }
        let needed = OperatingSystemVersion(majorVersion: parts.first ?? 13, minorVersion: parts.count > 1 ? parts[1] : 0, patchVersion: 0)
        return ProcessInfo.processInfo.isOperatingSystemAtLeast(needed)
    }

    init(id: String, name: String, bundleID: String, repository: String, slogan: [String: String], summary: [String: String], minimumSystem: String, symbol: String, colours: [String],
         features: [String: [String]] = [:], screenshots: [String: [String]] = [:], megabytes: Int? = nil) {
        (self.id, self.name, self.bundleID, self.repository) = (id, name, bundleID, repository)
        (self.slogan, self.summary, self.minimumSystem, self.symbol, self.colours) = (slogan, summary, minimumSystem, symbol, colours)
        (self.features, self.screenshots, self.megabytes) = (features, screenshots, megabytes)
    }

    /// The list comes from the internet: nothing impossible on the screen.
    private static func sensible(_ megabytes: Int?) -> Int? { megabytes.flatMap { (1...100_000).contains($0) ? $0 : nil } }
    var expectedSize: Int64? { megabytes.map { Int64($0) * 1_000_000 } }

    /// Pictures that may be shown: https on GitHub only.
    var screenshotURLs: [URL] { Self.safe(screenshots[Translations.language] ?? screenshots["en"] ?? []) }
    /// The English pictures, for a picture in the own language that does not load (removed or renamed in the app's repository).
    var fallbackScreenshotURLs: [URL] { Self.safe(screenshots["en"] ?? []) }
    private static func safe(_ list: [String]) -> [URL] {
        list.compactMap(URL.init).filter(isPicture)
    }
    /// Only from GitHub itself: "evilgithubusercontent.com" is someone else.
    static func isPicture(_ link: URL) -> Bool {
        guard link.scheme == "https", let host = link.host?.lowercased() else { return false }
        return host == "githubusercontent.com" || host.hasSuffix(".githubusercontent.com")
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        bundleID = try c.decode(String.self, forKey: .bundleID)
        repository = try c.decode(String.self, forKey: .repository)
        slogan = c.value(.slogan, slogan); summary = c.value(.summary, summary)
        minimumSystem = c.value(.minimumSystem, minimumSystem); symbol = c.value(.symbol, symbol)
        colours = c.value(.colours, colours); features = c.value(.features, features); screenshots = c.value(.screenshots, screenshots); iconURL = c.value(.iconURL, iconURL); megabytes = Self.sensible(c.value(.megabytes, megabytes)); isHidden = c.value(.isHidden, isHidden)
    }
}

enum Catalog {
    /// Always there, also without internet.
    static let builtIn: [CatalogApp] = [
        CatalogApp(id: "velieko", name: "Velieko", bundleID: "io.github.catelixs.velieko", repository: "catelixs/Velieko",
                   slogan: ["en": "Bring your desktop to life.", "nl": "Breng je bureaublad tot leven."],
                   summary: ["en": "Live wallpapers for your Mac: your own videos and photos, or calm, moving landscapes. With a clock on your desktop.",
                             "nl": "Bewegende achtergronden voor je Mac: je eigen video's en foto's, of rustige, bewegende landschappen. Met een klok op je bureaublad."],
                   minimumSystem: "13.0", symbol: "photo.on.rectangle.angled", colours: ["#3FA9F5", "#7A4DFF"],
                   features: ["en": ["Your own videos, GIFs and photos as wallpaper", "Live templates, such as Aurora and Mountain Day",
                                     "A clock on your desktop, in any font, and its own for every wallpaper",
                                     "The clock can stay behind someone who moves in your video (from macOS 14)", "Desktop, lock screen and screen saver, on every screen",
                                     "Battery, Balanced or Quality: you choose"],
                              "nl": ["Je eigen video's, GIF's en foto's als achtergrond", "Live sjablonen, zoals Poollicht en Bergdag",
                                     "Een klok op je bureaublad, in elk lettertype, en voor elke wallpaper een eigen",
                                     "De klok kan achter iemand blijven die beweegt in je video (vanaf macOS 14)", "Bureaublad, vergrendelscherm en schermbeveiliging, op elk scherm",
                                     "Batterij, Gebalanceerd of Kwaliteit: jij kiest"]],
                   screenshots: ["en": [raw("Velieko", "docs/images/venster.png"), raw("Velieko", "docs/images/sjablonen.jpg")],
                                 "nl": [raw("Velieko", "docs/images/venster-nl.png"), raw("Velieko", "docs/images/sjablonen-nl.jpg")]], megabytes: 169),
        CatalogApp(id: "curviko", name: "Curviko", bundleID: "io.github.catelixs.curviko", repository: "catelixs/Curviko",
                   slogan: ["en": "Make your cursor your own.", "nl": "Maak je cursor van jezelf."],
                   summary: ["en": "Custom cursors, trails, motion blur, click effects and a little buddy that follows your mouse.",
                             "nl": "Eigen cursors, een spoor, bewegingsonscherpte, klikeffecten en een vriendje dat je muis volgt."],
                   minimumSystem: "14.0", symbol: "cursorarrow.motionlines", colours: ["#FF9F2E", "#FF5CA8"],
                   features: ["en": ["Dozens of themes for your cursor, most of them moving", "Your own cursor from an emoji, a photo, a GIF or pixel art",
                                     "Trails, motion blur and click effects", "Up to six buddies that follow your cursor",
                                     "Handy tools: find my cursor, spotlight and presentation mode"],
                              "nl": ["Tientallen thema's voor je cursor, de meeste bewegen", "Je eigen cursor van een emoji, foto, GIF of pixelart",
                                     "Spoor, bewegingsonscherpte en klikeffecten", "Tot zes vriendjes die je cursor volgen",
                                     "Handige hulpjes: vind mijn cursor, spotlight en presentatiemodus"]],
                   screenshots: ["en": [raw("Curviko", "docs/images/cursors.png"), raw("Curviko", "docs/images/themes.png"), raw("Curviko", "docs/images/buddy.png")]], megabytes: 9),
        CatalogApp(id: "widiko", name: "Widiko", bundleID: "io.github.catelixs.widiko", repository: "catelixs/Widiko",
                   slogan: ["en": "Widgets you design yourself.", "nl": "Widgets die je zelf ontwerpt."],
                   summary: ["en": "Desktop widgets for your Mac: clocks, weather, calendar, photos and more. No code, no subscription.",
                             "nl": "Widgets voor je bureaublad: klokken, weer, agenda, foto's en meer. Geen code, geen abonnement."],
                   minimumSystem: "13.0", symbol: "square.grid.2x2.fill", colours: ["#34C76A", "#0A84FF"],
                   features: ["en": ["Dozens of ready-made widgets: clocks, calendar, weather, photos and more", "Widgets to click: apps, notes, focus timer, habits",
                                     "Stacks, folders and a to-do list on your desktop", "Other letters for one widget or all of them", "Put them in place on a preview of your own desktop", "Seven styles with one click, and every detail when you want it",
                                     "Works together with Velieko"],
                              "nl": ["Tientallen kant-en-klare widgets: klokken, agenda, weer, foto's en meer", "Widgets om op te klikken: apps, notities, focustimer, gewoontes",
                                     "Stapels, mappen en een takenlijst op je bureaublad", "Andere letters voor één widget of voor allemaal", "Zet ze op hun plek in een voorbeeld van je eigen bureaublad", "Zeven stijlen met één klik, en elk detail als je dat wilt",
                                     "Werkt samen met Velieko"]],
                   screenshots: ["en": ["window", "typography"].map { raw("Widiko", "docs/images/readme/\($0)-en.webp") },
                                 "nl": ["window", "typography"].map { raw("Widiko", "docs/images/readme/\($0)-nl.webp") }], megabytes: 15),
        CatalogApp(id: "ikooniko", name: "Ikooniko", bundleID: "io.github.catelixs.ikooniko", repository: "catelixs/Ikooniko",
                   slogan: ["en": "Make your icons your own.", "nl": "Maak je iconen van jezelf."],
                   summary: ["en": "Other icons for your apps and folders, folder colours, and packs that restyle your whole Mac at once.",
                             "nl": "Andere iconen voor je apps en mappen, gekleurde mappen, en pakketten die je hele Mac in één keer een nieuwe stijl geven."],
                   minimumSystem: "14.0", symbol: "folder.fill", colours: ["#6FD3FF", "#B04CF0"],
                   features: ["en": ["Other icons for apps and folders, also many at once", "Your own images, symbols, emoji or text",
                                     "Folder colours and gradients", "Ready-made styles, and packs for your whole Mac",
                                     "Your icons come back after an app updates", "An icon for a group in Dockiko"],
                              "nl": ["Andere iconen voor apps en mappen, ook veel tegelijk", "Je eigen afbeeldingen, symbolen, emoji of tekst",
                                     "Mapkleuren en kleurverlopen", "Kant-en-klare stijlen, en pakketten voor je hele Mac",
                                     "Je iconen komen terug als een app is bijgewerkt", "Een icoon voor een groep in Dockiko"]],
                   screenshots: ["en": [raw("Ikooniko", "docs/images/icons.png"), raw("Ikooniko", "docs/images/packs.png")],
                                 "nl": [raw("Ikooniko", "docs/images/icons-nl.png"), raw("Ikooniko", "docs/images/packs-nl.png")]], megabytes: 8),
        CatalogApp(id: "dockiko", name: "Dockiko", bundleID: "io.github.catelixs.dockiko", repository: "catelixs/Dockiko",
                   slogan: ["en": "Make your Dock your own.", "nl": "Maak je Dock van jezelf."],
                   summary: ["en": "A Dock of your own, with looks, animations and tidy groups, next to the Dock of your Mac or in its place.",
                             "nl": "Een Dock van jezelf, met looks, animaties en nette groepjes, naast de Dock van je Mac of in plaats daarvan."],
                   minimumSystem: "13.0", symbol: "dock.rectangle", colours: ["#FFC83D", "#FF6A3D"],
                   features: ["en": ["Ready-made looks with one click, or your own colours", "The real glass of macOS (from macOS 26)", "Icons that wave, tilt or glow under your mouse",
                                     "Folders, lines and labels to keep your apps tidy", "A Trash that shows how full it is", "Profiles, for example for work and free time",
                                     "A search bar for apps, files and sums"],
                              "nl": ["Kant-en-klare looks met één klik, of je eigen kleuren", "Het echte glas van macOS (vanaf macOS 26)", "Iconen die golven, kantelen of gloeien onder je muis",
                                     "Mappen, streepjes en labels om je apps netjes te houden", "Een prullenmand die laat zien hoe vol hij is", "Profielen, bijvoorbeeld voor werk en vrije tijd",
                                     "Een zoekbalk voor apps, bestanden en sommen"]],
                   screenshots: ["en": ["looks", "hover", "window"].map { raw("Dockiko", "docs/images/readme/\($0)-en.svg") },
                                 "nl": ["looks", "hover", "window"].map { raw("Dockiko", "docs/images/readme/\($0)-nl.svg") }], megabytes: 7)
    ]

    private static func raw(_ repository: String, _ path: String) -> String {
        "https://raw.githubusercontent.com/catelixs/\(repository)/main/\(path)"
    }

    /// The newest list, so new apps show up without a new Nuviko.
    static let remote = URL(string: "https://raw.githubusercontent.com/\(AppInfo.repository)/main/catalog.json")!
    private static var saved: URL { AppInfo.support.appendingPathComponent("catalog.json") }

    private struct File: Decodable { let apps: [Lenient<CatalogApp>] }

    /// The built-in apps with what the list on GitHub changes or adds. Damaged or untrusted entries are left out.
    static func merge(_ extra: [CatalogApp]) -> [CatalogApp] {
        var apps = builtIn
        for app in extra where app.isTrusted {
            if let index = apps.firstIndex(where: { $0.id == app.id }) {
                // The way to find and install it stays as it was built in; the list only adds to the rest.
                var changed = apps[index]
                let standard = CatalogApp(id: "", name: "", bundleID: "", repository: "", slogan: [:], summary: [:], minimumSystem: "13.0", symbol: "app.fill", colours: ["#6C6BFF", "#B04CF0"])
                changed.slogan.merge(app.slogan) { $1 }
                changed.summary.merge(app.summary) { $1 }
                changed.features.merge(app.features) { $1 }
                changed.screenshots.merge(app.screenshots) { $1 }
                if app.minimumSystem != standard.minimumSystem { changed.minimumSystem = app.minimumSystem }
                if app.symbol != standard.symbol { changed.symbol = app.symbol }
                if app.colours != standard.colours { changed.colours = app.colours }
                changed.iconURL = app.iconURL ?? changed.iconURL
                changed.megabytes = app.megabytes ?? changed.megabytes
                changed.isHidden = app.isHidden
                apps[index] = changed
            } else if !apps.contains(where: { $0.bundleID.lowercased() == app.bundleID.lowercased() || $0.name.lowercased() == app.name.lowercased() }),
                      app.name.lowercased() != AppInfo.displayName.lowercased() {
                // A new app never takes the bundle ID or the name of another: the name is also its settings folder.
                apps.append(app)
            }
        }
        return apps.filter { !$0.isHidden }
    }

    static func decode(_ data: Data) -> [CatalogApp]? {
        (try? JSONDecoder().decode(File.self, from: data)).map { $0.apps.compactMap(\.value) }
    }

    /// What was fetched last time.
    static func load() -> [CatalogApp] {
        merge((try? Data(contentsOf: saved)).flatMap(decode) ?? [])
    }

    static func fetch() async -> [CatalogApp]? {
        guard !AppInfo.isTest, let data = try? await GitHub.fetch(remote), let apps = decode(data) else { return nil }
        try? FileManager.default.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
        try? data.write(to: saved, options: .atomic)
        return merge(apps)
    }
}

extension Dictionary where Key == String, Value == String {
    /// The text in the language of the window, otherwise English.
    var localized: String { self[Translations.language] ?? self["en"] ?? values.first ?? "" }
}

extension Dictionary where Key == String, Value == [String] {
    var localized: [String] { self[Translations.language] ?? self["en"] ?? [] }
}

// MARK: - Pictures

/// The icon of an app: from the copy on this Mac, from Nuviko itself, or from the list on GitHub.
enum AppIcons {
    private static var cache: [String: NSImage] = [:]
    /// The window asks on the main thread, `fetchMissing` in the background.
    private static let lock = NSLock()

    /// After an update the app may have a new icon.
    static func forget(_ id: String) { lock.withLock { cache = cache.filter { $0.key != id && !$0.key.hasPrefix(id + "/") } } }

    static func image(_ app: CatalogApp, installed: URL?) -> NSImage? {
        let key = app.id + (installed?.path ?? "")
        if let image = lock.withLock({ cache[key] }) { return image }
        var image: NSImage?
        if let installed, installed.pathExtension == "app" { image = NSWorkspace.shared.icon(forFile: installed.path) }
        else if let url = bundled(app) {
            image = NSImage(contentsOf: url)
        } else if let saved = try? Data(contentsOf: downloaded(app)) {
            image = NSImage(data: saved)
        }
        if let image { lock.withLock { cache[key] = image } }
        return image
    }

    /// The picture that comes with Nuviko. A debug build is no app bundle: it takes the one in the repository,
    /// so test screenshots show the real icons instead of symbols or a folder.
    private static func bundled(_ app: CatalogApp) -> URL? {
        if let url = Bundle.main.url(forResource: app.name, withExtension: "png", subdirectory: "Icons") { return url }
        #if DEBUG
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let file = repo.appendingPathComponent("Resources/Icons/\(app.name).png")
        if FileManager.default.fileExists(atPath: file.path) { return file }
        #endif
        return nil
    }

    /// What an app looks like, for people who do not have it yet (Resources/Previews).
    static func preview(_ app: CatalogApp) -> NSImage? {
        let key = "preview/" + app.id
        if let image = lock.withLock({ cache[key] }) { return image }
        var file = Bundle.main.url(forResource: app.name, withExtension: "jpg", subdirectory: "Previews")
        #if DEBUG
        file = file ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources/Previews/\(app.name).jpg")
        #endif
        guard let file, let image = NSImage(contentsOf: file) else { return nil }
        lock.withLock { cache[key] = image }
        return image
    }

    static func clearDownloaded() {
        lock.withLock { cache = [:] }
        try? FileManager.default.removeItem(at: AppInfo.support.appendingPathComponent("Icons"))
    }

    private static func downloaded(_ app: CatalogApp) -> URL { AppInfo.support.appendingPathComponent("Icons/\(app.id).png") }

    /// For apps that came from the list on GitHub. Only small pictures, and only from GitHub itself.
    static func fetchMissing(_ apps: [CatalogApp]) async {
        for app in apps where image(app, installed: nil) == nil {
            guard let link = app.iconURL.flatMap(URL.init), CatalogApp.isPicture(link),
                  let data = try? await GitHub.fetch(link), data.count < 2_000_000, NSImage(data: data) != nil else { continue }
            try? FileManager.default.createDirectory(at: downloaded(app).deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: downloaded(app), options: .atomic)
        }
    }
}

/// The icon in a rounded square, or a tile with a symbol when there is no picture.
struct AppIconView: View {
    let app: CatalogApp
    let installed: URL?
    var size = 64.0

    var body: some View {
        if let image = AppIcons.image(app, installed: installed) {
            Image(nsImage: image).resizable().interpolation(.high).frame(width: size, height: size)
        } else {
            RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                .fill(LinearGradient(colors: app.colours.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(Image(systemName: app.symbol).font(.system(size: size * 0.42, weight: .medium)).foregroundColor(.white))
                .frame(width: size * 0.82, height: size * 0.82).frame(width: size, height: size)
        }
    }
}
