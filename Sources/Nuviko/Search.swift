import SwiftUI

/// Words that all have to be in a text, in any order. Capitals and accents do not matter.
struct Wanted {
    private let words: [String]
    var isEmpty: Bool { words.isEmpty }

    init(_ query: String) { words = Array(Set(Self.plain(String(query.prefix(200))).split(whereSeparator: \.isWhitespace).map(String.init))) }

    static func plain(_ text: String) -> String { text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }

    func fits(_ texts: [String]) -> Bool {
        let all = Self.plain(texts.joined(separator: "\n"))
        return words.allSatisfy { all.contains($0) }
    }

    /// A text in the code and what it is called in Dutch: both can be typed, whatever the language of Nuviko is.
    static func both(_ english: String) -> [String] { [english, Translations.dutch[english]].compactMap { $0 } }
}

/// One setting that can be found with ⌘F.
struct Setting: Identifiable, Equatable {
    let tab: Tab
    /// Its name: the English text of the code, also what lights up on the page.
    let title: String
    /// Other words people may use, English and Dutch.
    var words = ""
    var id: String { tab.rawValue + "|" + title }

    /// A test looks whether every name is still on its page.
    static let all: [Setting] = [
        .init(tab: .settings, title: "Language", words: "english dutch nederlands engels translation vertaling"),
        .init(tab: .settings, title: "Open at login", words: "start startup boot automatic opstarten automatisch inloggen aanzetten"),
        .init(tab: .settings, title: "Opens with", words: "start page first startpagina eerste pagina begin"),
        .init(tab: .settings, title: "Menu bar", words: "icon status bar number background icoon aantal bovenin achtergrond"),
        .init(tab: .settings, title: "New apps go to", words: "folder applications place map programma's plek"),
        .init(tab: .settings, title: "What Nuviko keeps", words: "privacy data files finder tracking gegevens bestanden map"),
        .init(tab: .settings, title: "Nuviko itself", words: "storage space cache clear disk opslag ruimte legen schijf"),
        .init(tab: .settings, title: "Previous versions", words: "storage old remove space going back opslag oude verwijderen ruimte teruggaan"),
        .init(tab: .settings, title: "How it works", words: "tour help explanation show around rondleiding hulp uitleg"),
        .init(tab: .settings, title: "Version", words: "about what's new number over wat is er nieuw nummer"),
        .init(tab: .settings, title: "Licence", words: "gpl open source about over licentie"),
        .init(tab: .settings, title: "Source code", words: "github open source broncode"),
        .init(tab: .settings, title: "Questions or problems", words: "report bug help idea contact melden fout hulp idee"),
        .init(tab: .settings, title: "Like the apps?", words: "coffee donate support ko-fi koffie doneren steunen trakteren"),
        .init(tab: .updates, title: "Look for new versions every day", words: "automatic check daily automatisch controleren dagelijks"),
        .init(tab: .updates, title: "Install updates by itself", words: "automatic update automatisch bijwerken"),
        .init(tab: .updates, title: "History", words: "put back previous undo update terugzetten vorige versie ongedaan"),
        .init(tab: .look, title: "Start with a theme", words: "light dark mode night appearance system licht donker nacht weergave blur frost snow space aurora sunset midnight blue green sneeuw ruimte poollicht zonsondergang middernacht blauw groen"),
        .init(tab: .look, title: "Surprise me", words: "random new look willekeurig verrassing"),
        .init(tab: .look, title: "Progress bar", words: "download shape ring wavy percentage colour color vorm golvend kleur"),
        .init(tab: .look, title: "Colour of buttons", words: "accent color kleur knoppen accentkleur"),
        .init(tab: .look, title: "Background", words: "wallpaper colour color achtergrond kleur"),
        .init(tab: .look, title: "Round corners", words: "square radius recht vierkant afgerond"),
        .init(tab: .look, title: "Solid panels", words: "transparent transparency see-through doorzichtig transparant doorschijnend"),
        .init(tab: .look, title: "Card size", words: "large small big wide groot klein breed"),
        .init(tab: .look, title: "Font", words: "letters text typeface tekst"),
        .init(tab: .look, title: "Moving effect", words: "snow stars rain mist animation sneeuw sterren regen animatie"),
        .init(tab: .look, title: "Names below the pictures", words: "labels titles titels"),
        .init(tab: .look, title: "Your styles", words: "save share file open bewaren opslaan delen bestand"),
        .init(tab: .look, title: "Back to the standard look", words: "reset default undo everything herstellen standaard alles ongedaan")
    ]
}

/// What ⌘F found: a page, an app or a setting.
enum Found: Identifiable, Equatable {
    case page(Tab), app(CatalogApp), setting(Setting)

    var id: String {
        switch self {
        case .page(let tab): return "page|" + tab.rawValue
        case .app(let app): return "app|" + app.id
        case .setting(let setting): return setting.id
        }
    }

    static func find(_ query: String, tabs: [Tab] = Tab.visible, apps: [CatalogApp] = Hub.shared.arranged) -> [Found] {
        let wanted = Wanted(query)
        guard !wanted.isEmpty else { return [] }
        // Its own name says more than another word for it.
        func isNamed(_ setting: Setting) -> Bool { wanted.fits(Wanted.both(setting.title)) }
        let settings = Setting.all.filter { wanted.fits(Wanted.both($0.title) + [$0.words, $0.tab.title]) }
        return tabs.filter { wanted.fits([$0.title]) }.map(Found.page)
            + apps.filter { wanted.fits([$0.name]) }.map(Found.app)
            + (settings.filter(isNamed) + settings.filter { !isNamed($0) }).map(Found.setting)
    }
}

/// The search window over the page: what is typed, what is found and which line is chosen.
final class Search: ObservableObject {
    static let shared = Search()
    @Published private(set) var isOpen = false
    @Published var query = "" { didSet { results = Found.find(query); chosen = 0 } }
    @Published private(set) var results: [Found] = []
    @Published var chosen = 0
    /// The setting that lights up on its page, in the language of the window.
    @Published private(set) var lit: String?
    private var turn = 0

    func open() {
        guard Tour.shared.step == nil else { return }
        query = ""
        isOpen = true
    }

    func close() { isOpen = false }

    func go(_ found: Found) {
        close()
        switch found {
        case .page(let tab): Navigation.shared.tab = tab
        case .app(let app): Navigation.shared.show(app)
        case .setting(let setting):
            Navigation.shared.tab = setting.tab
            lit = L(setting.title)
            turn += 1
            let now = turn
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in if self?.turn == now { self?.lit = nil } }
        }
    }

    /// Keys while it is open. True when it did something with it; the rest is for the text field.
    func handle(_ key: UInt16) -> Bool {
        guard isOpen else { return false }
        switch key {
        case 53: close()
        case 125: if !results.isEmpty { chosen = min(chosen + 1, results.count - 1) }
        case 126: chosen = max(chosen - 1, 0)
        case 36, 76: if results.indices.contains(chosen) { go(results[chosen]) }
        default: return false
        }
        return true
    }
}

struct SearchPanel: View {
    @ObservedObject private var search = Search.shared
    @ObservedObject private var hub = Hub.shared
    @Environment(\.style) private var style
    @FocusState private var isTyping: Bool

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.35).contentShape(Rectangle()).onTapGesture { search.close() }.accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").font(.system(size: 16)).foregroundColor(.secondary)
                    TextField(L("Search settings, pages and apps"), text: $search.query).textFieldStyle(.plain).font(.system(size: 17)).focused($isTyping)
                    Button { search.close() } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.secondary) }
                        .buttonStyle(.plain).accessibilityLabel(L("Close"))
                }
                .padding(.horizontal, 16).frame(height: 50)
                if !search.query.trimmingCharacters(in: .whitespaces).isEmpty {
                    Divider()
                    if search.results.isEmpty {
                        Note(L("Nothing found. Try another word, such as “dark” or “updates”.")).padding(16)
                    } else { list }
                }
            }
            .frame(width: 480)
            .background(style.shape().fill(Color(nsColor: .windowBackgroundColor)))
            .overlay(style.shape().strokeBorder(Color(nsColor: style.border), lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 24, y: 10)
            .padding(.top, 90)
            .accessibilityAddTraits(.isModal)
        }
        .onAppear { DispatchQueue.main.async { isTyping = true } }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(Array(search.results.enumerated()), id: \.element.id) { index, found in
                        Button { search.go(found) } label: { line(found, isOn: index == search.chosen) }
                            .buttonStyle(.plain).accessibilityAddTraits(index == search.chosen ? .isSelected : [])
                    }
                }
                .padding(8)
            }
            .frame(maxHeight: 340).fixedSize(horizontal: false, vertical: true)
            .onChange(of: search.chosen) { new in if search.results.indices.contains(new) { proxy.scrollTo(search.results[new].id) } }
        }
    }

    private func line(_ found: Found, isOn: Bool) -> some View {
        HStack(spacing: 10) {
            switch found {
            case .page(let tab):
                Image(systemName: tab.symbol).frame(width: 22)
                Text(tab.title)
                Spacer()
                Text(L("Page")).font(.system(size: 11)).foregroundColor(.secondary)
            case .app(let app):
                AppIconView(app: app, installed: hub.installed[app.id], size: 22)
                Text(app.name)
                Spacer()
                Text(L("App")).font(.system(size: 11)).foregroundColor(.secondary)
            case .setting(let setting):
                Image(systemName: setting.tab.symbol).foregroundColor(.secondary).frame(width: 22)
                Text(L(setting.title))
                Spacer()
                Text(setting.tab.title).font(.system(size: 11)).foregroundColor(.secondary)
            }
        }
        .font(.system(size: 13)).padding(.horizontal, 10).frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(isOn ? style.accentColor.opacity(0.25) : .clear))
        .contentShape(Rectangle())
    }
}

// MARK: - Lighting up on the page

private struct LitKey: EnvironmentKey { static let defaultValue: String? = nil }
extension EnvironmentValues {
    /// The setting that ⌘F just went to.
    var lit: String? { get { self[LitKey.self] } set { self[LitKey.self] = newValue } }
}

private struct Spot: ViewModifier {
    let title: String
    @Environment(\.lit) private var lit
    @Environment(\.style) private var style

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(style.accentColor.opacity(lit == title ? 0.3 : 0)).padding(.horizontal, -7).padding(.vertical, -4))
            .id("spot|" + title)
    }
}

extension View {
    /// ⌘F can go to this place.
    func spot(_ title: String) -> some View { modifier(Spot(title: title)) }
}

/// A page that scrolls to the setting ⌘F went to.
struct FindablePage<Content: View>: View {
    @ViewBuilder let content: Content
    @ObservedObject private var search = Search.shared
    @Environment(\.accessibilityReduceMotion) private var isStill

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView { content.environment(\.lit, search.lit) }
                .onAppear { show(search.lit, proxy) }
                .onChange(of: search.lit) { show($0, proxy) }
        }
    }

    private func show(_ title: String?, _ proxy: ScrollViewProxy) {
        guard let title else { return }
        // The page may have to be made first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            withAnimation(isStill ? nil : .easeInOut(duration: 0.25)) { proxy.scrollTo("spot|" + title, anchor: .center) }
        }
    }
}

/// The way to ⌘F for people who do not know the keys.
struct FindButton: View {
    var body: some View {
        Button { Search.shared.open() } label: { Label(L("Find a setting"), systemImage: "magnifyingglass") }
            .controlSize(.small).help(L("Find a setting") + " (⌘F)")
    }
}
