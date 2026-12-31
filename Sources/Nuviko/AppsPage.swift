import SwiftUI

/// Every app of the family, to search and filter. A click on an app opens its own page.
struct LibraryPage: View {
    @ObservedObject var hub: Hub
    @ObservedObject private var navigation = Navigation.shared
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var updates = Updates.shared
    @Local private var search = ""
    @Local private var filter = Filter.all
    @Local private var arranging = false

    enum Filter: CaseIterable {
        case all, installed, notInstalled, updates

        var title: String {
            switch self {
            case .all: return L("All apps")
            case .installed: return L("Installed")
            case .notInstalled: return L("Not installed")
            case .updates: return L("Updates")
            }
        }
        var icon: String {
            switch self {
            case .all: return "square.grid.2x2"
            case .installed: return "checkmark.circle"
            case .notInstalled: return "arrow.down.circle"
            case .updates: return "arrow.triangle.2.circlepath"
            }
        }
    }

    private var shown: [CatalogApp] {
        let words = search.trimmingCharacters(in: .whitespaces).lowercased()
        return hub.arranged.filter { app in
            let fits: Bool
            switch filter {
            case .all: fits = true
            case .installed: fits = hub.installed[app.id] != nil || hub.workingCopies[app.id] != nil
            case .notInstalled: fits = hub.installed[app.id] == nil && hub.workingCopies[app.id] == nil
            case .updates: fits = hub.state(app).isUpdate
            }
            return fits && (words.isEmpty || [app.name, app.slogan.localized, app.summary.localized].contains { $0.lowercased().contains(words) })
        }
    }

    /// Nuviko itself is part of the family too: a card of its own, first, that is never hidden.
    private var showsNuviko: Bool {
        let words = search.trimmingCharacters(in: .whitespaces).lowercased()
        let fits: Bool
        switch filter {
        case .all, .installed: fits = true
        case .notInstalled: fits = false
        case .updates: fits = updates.available != nil
        }
        return fits && (words.isEmpty || ["Nuviko", NuvikoCard.slogan, NuvikoCard.summary].contains { $0.lowercased().contains(words) })
    }

    var body: some View {
        if let id = navigation.detail, let app = hub.apps.first(where: { $0.id == id }) {
            AppDetailPage(app: app, hub: hub)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    OfflineNotice(.downloads, dutch: Translations.language == "nl")
                    HStack(spacing: 8) {
                        SearchField(text: $search, prompt: L("Search apps")).frame(maxWidth: 260)
                        ForEach(Filter.allCases, id: \.self) { option in
                            Chip(title: option.title + count(option), icon: option.icon, isOn: filter == option) { filter = option }
                        }
                        Spacer()
                        Button { settings.change { $0.compactCards.toggle() } } label: {
                            Image(systemName: settings.values.compactCards ? "rectangle.grid.1x2" : "rectangle.grid.2x2")
                        }
                        .help(settings.values.compactCards ? L("Large cards") : L("Compact cards"))
                        Button { arranging = true } label: { Label(L("Arrange"), systemImage: "arrow.up.arrow.down") }
                            .help(L("Put the apps in your own order, or hide apps"))
                    }
                    if shown.isEmpty && !showsNuviko {
                        Panel {
                            Text(L("No apps found")).font(.system(size: 14, weight: .semibold))
                            Note(search.isEmpty ? L("Nothing here at the moment.") : L("Try other words, or look in all apps."))
                        }
                    }
                    if search.isEmpty, filter == .notInstalled || filter == .all && hub.isWelcoming { InstallAllRow(hub: hub) }
                    let compact = settings.values.compactCards
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: compact ? 290 : 340), spacing: compact ? 10 : 16)], spacing: compact ? 10 : 16) {
                        if showsNuviko { NuvikoCard(compact: compact) }
                        ForEach(shown) { app in AppCard(app: app, hub: hub, compact: compact) }
                    }
                    .tourSpot(.list)
                    let hidden = hub.apps.count - hub.arranged.count
                    if hidden > 0 {
                        Button(hidden == 1 ? L("1 app is hidden. Show…") : L("%d apps are hidden. Show…", hidden)) { arranging = true }
                            .buttonStyle(.link).font(.system(size: 12)).frame(maxWidth: .infinity, alignment: .center)
                    }
                    Note(L("All apps are free and open source. Apps installed with Nuviko open without the warning of macOS."))
                        .frame(maxWidth: .infinity, alignment: .center).padding(.top, 4)
                }
                .padding(.horizontal, 24).padding(.vertical, 6).frame(maxWidth: 1100).frame(maxWidth: .infinity)
            }
            .sheet(isPresented: $arranging) { ArrangeSheet(hub: hub, settings: settings) }
        }
    }

    private func count(_ option: Filter) -> String {
        guard option == .updates else { return "" }
        let n = hub.updates.count + (updates.available == nil ? 0 : 1)
        return n > 0 ? " (\(n))" : ""
    }
}

/// All apps in one go, for who wants to try everything. It goes away as soon as it is clicked.
private struct InstallAllRow: View {
    @ObservedObject var hub: Hub
    @ObservedObject private var online = NuvikoOnline.shared

    var body: some View {
        let missing = hub.missing, bytes = missing.reduce(0) { $0 + $1.release.size }
        if missing.count > 1 {
            HStack(spacing: 10) {
                Text(L("Want to try them all? Nothing opens by itself, so you can begin with one.")).font(.system(size: 12)).foregroundColor(.quiet)
                Spacer(minLength: 4)
                if bytes > 0 { Text(Diagnostics.bytes(Int64(bytes))).font(.system(size: 12)).foregroundColor(.quiet) }
                Button(L("Install all (%d)", missing.count)) { Task { await hub.installAll() } }.disabled(!online.isOnline)
            }
        }
    }
}

struct SearchField: View {
    @Binding var text: String
    let prompt: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundColor(.quiet)
            TextField(prompt, text: $text).textFieldStyle(.plain)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.quiet) }.buttonStyle(.plain).accessibilityLabel(L("Clear"))
            }
        }
        .padding(.horizontal, 9).frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.07)))
    }
}

// MARK: - The state of all apps

/// Whether there are updates, with the buttons for them. On the home page and the updates page.
struct UpdateSummary: View {
    @ObservedObject var hub: Hub
    /// On the updates page the app itself is right below, with its own button.
    var hasRowsBelow = false
    @ObservedObject private var online = NuvikoOnline.shared
    @ObservedObject private var nuviko = Updates.shared
    @Environment(\.style) private var style

    var body: some View {
        let updates = hub.updates
        HStack(spacing: 14) {
            let isRenewing = nuviko.state == .installing
            let none = updates.isEmpty && nuviko.available == nil && !isRenewing
            // With no apps yet a green check would say "all done" while nothing has started: point to the library instead.
            let unknown = none && hub.lastCheckFailed
            let empty = none && hub.installed.isEmpty && !unknown
            Image(systemName: !online.isOnline ? "wifi.slash" : unknown ? "exclamationmark.triangle.fill" : empty ? "square.grid.2x2.fill" : none ? "checkmark.seal.fill" : "arrow.down.circle.fill")
                .font(.system(size: 30)).foregroundColor(!online.isOnline || unknown ? .notice : empty ? style.accentColor : none ? .green : style.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(headline(updates)).familyHeading(17)
                TimelineView(.periodic(from: .now, by: 30)) { _ in
                    Text(online.isOnline ? detail : L("Installing and updating work again once you are online. Your apps work as usual."))
                        .font(.system(size: 12)).foregroundColor(.quiet)
                }
            }
            Spacer()
            if isRenewing { UpdateBar(part: nuviko.part) } else if hub.isChecking { ProgressView().controlSize(.small) }
            if empty && online.isOnline && !hub.isChecking {
                // Nothing to check yet: the first step is choosing an app.
                Button(L("Open the App Library")) { Navigation.shared.tab = .library }.buttonStyle(.familyMain)
            } else {
                Button(L("Check now")) { Task { await hub.check() } }.disabled(hub.isChecking || isRenewing || !online.isOnline)
            }
            let allowed = hub.allowedUpdates
            if hasRowsBelow && allowed.count < 2 {
                EmptyView()
            } else if !allowed.isEmpty {
                Button(allowed.count == 1 ? L("Update") : L("Update all (%d)", allowed.count)) { Task { await hub.updateAll() } }
                    .buttonStyle(.familyMain).disabled(!hub.activity.isEmpty || !online.isOnline)
            } else if updates.isEmpty, let release = nuviko.available {
                Button(Updater.canInstall ? L("Update") : L("Go to download")) { nuviko.install(release) }
                    .buttonStyle(.familyMain).disabled(!hub.activity.isEmpty || !online.isOnline)
            }
        }
        .controlSize(.large)
        .padding(16)
        .background(style.shape().fill(Color(nsColor: style.box)))
        .overlay(style.shape().strokeBorder(Color(nsColor: style.border), lineWidth: 1))
    }

    private func headline(_ updates: [CatalogApp]) -> String {
        if hub.lastCheck == nil && hub.isChecking { return L("Looking for new versions…") }
        if !online.isOnline { return L("You are offline") }
        if nuviko.state == .installing { return L("Nuviko is being updated") }
        if updates.isEmpty, let release = nuviko.available { return L("Nuviko %@ is ready", release.version) }
        // Without an answer there may be updates we do not know of.
        if updates.isEmpty, hub.lastCheckFailed { return L("GitHub could not be reached") }
        switch updates.count {
        case 0: return hub.installed.isEmpty ? L("Choose an app to begin") : L("All your apps are up to date")
        case 1: return L("A new version of %@", updates[0].name)
        default: return L("%d updates are ready", updates.count)
        }
    }

    private var detail: String {
        if nuviko.state == .installing { return L("Nuviko starts again by itself.") }
        let count = hub.installed.count
        let have = count == 0 ? L("No apps of the family on this Mac yet") : count == 1 ? L("1 app on this Mac") : L("%d apps on this Mac", count)
        guard let last = hub.lastCheck else { return have }
        return have + " · " + L("checked %@", last.ago)
    }
}

// MARK: - One app

/// One app, with what you can do with it now. A click opens its page.
/// The card of Nuviko itself. It is always installed (you are using it), so it only offers its own update.
/// A click goes to the updates page, where Nuviko's own row tells more.
struct NuvikoCard: View {
    var compact = false
    @ObservedObject private var updates = Updates.shared
    @ObservedObject private var online = NuvikoOnline.shared
    @Environment(\.style) private var style
    @Local private var isHovered = false

    static var slogan: String { L("All your apps in one place.") }
    static var summary: String { L("Installs, updates and looks after every app of the family. You are using it right now.") }

    var body: some View {
        let update = updates.available
        Group {
            if compact {
                HStack(spacing: 10) {
                    icon(40)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Nuviko").familyHeading(15).lineLimit(1)
                        Text(Self.slogan).font(.system(size: 11)).foregroundColor(.quiet).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    action.controlSize(.small).fixedSize()
                }
                .padding(10)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 14) {
                        icon(72)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 7) {
                                Text("Nuviko").familyHeading(19)
                                if update != nil { Tag(text: L("Update"), colour: style.accentColor) } else { Tag(text: L("This app"), colour: .green) }
                            }
                            Text(Self.slogan).font(.system(size: 13, weight: .medium))
                            Text(Self.summary).font(.system(size: 12)).foregroundColor(.quiet).fixedSize(horizontal: false, vertical: true).lineLimit(3)
                        }
                        Spacer(minLength: 0)
                    }
                    Spacer(minLength: 0)
                    HStack(spacing: 8) {
                        Text(line).font(.system(size: 12)).foregroundColor(.quiet).lineLimit(1)
                        Spacer(minLength: 4)
                        action
                    }
                    .controlSize(.regular).frame(minHeight: 28)
                }
                .padding(16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(CardFill(id: "nuviko", isHovered: isHovered))
        .overlay(style.shape().strokeBorder(update != nil ? style.accentColor.opacity(0.7) : Color(nsColor: style.border), lineWidth: update != nil ? 2 : 1))
        .contentShape(style.shape())
        .onTapGesture { Navigation.shared.tab = .updates }
        .onHover { isHovered = $0 }
        .help(L("Show the versions of Nuviko"))
    }

    private func icon(_ size: CGFloat) -> some View {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: size, height: size)
    }

    private var line: String {
        if let release = updates.available { return L("Version %@ → %@", AppInfo.version, release.version) }
        if updates.state == .installing { return L("Installing…") }
        return L("Version %@", AppInfo.version)
    }

    @ViewBuilder private var action: some View {
        if updates.state == .installing {
            ProgressView().controlSize(.small)
        } else if let release = updates.available {
            Button(Updater.canInstall ? L("Update") : L("Go to download")) { updates.install(release) }
                .buttonStyle(.familyMain).disabled(!online.isOnline)
        }
    }
}

struct AppCard: View {
    let app: CatalogApp
    @ObservedObject var hub: Hub
    var compact = false
    @Environment(\.style) private var style
    @Local private var isHovered = false

    var body: some View {
        let state = hub.state(app)
        Group {
            if compact { small(state) } else { large(state) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(CardFill(app: app, isHovered: isHovered))
        .overlay(style.shape().strokeBorder(state.isUpdate ? style.accentColor.opacity(0.7) : Color(nsColor: style.border), lineWidth: state.isUpdate ? 2 : 1))
        .contentShape(style.shape())
        .onTapGesture { Navigation.shared.show(app) }
        .onHover { isHovered = $0 }
        .help(L("Show more about %@", app.name))
    }

    /// One row: icon, name, state and the button.
    private func small(_ state: AppState) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                AppIconView(app: app, installed: hub.installed[app.id], size: 40)
                VStack(alignment: .leading, spacing: 1) {
                    // The button already tells the state; a badge would not fit.
                    CardName(app: app, size: 15)
                    Text(app.slogan.localized).font(.system(size: 11)).foregroundColor(.quiet).lineLimit(1)
                }
                Spacer(minLength: 4)
                AppActions(app: app, hub: hub, compact: true, narrow: true).controlSize(.small).fixedSize()
            }
            if let failure = hub.failures[app.id] { FailureLine(app: app, hub: hub, text: failure) }
            ElsewhereLine(app: app, hub: hub)
        }
        .padding(10)
    }

    private func large(_ state: AppState) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                AppIconView(app: app, installed: hub.installed[app.id], size: 72)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        CardName(app: app, size: 19)
                        StateBadge(state: state)
                    }
                    Text(app.slogan.localized).font(.system(size: 13, weight: .medium))
                    Text(app.summary.localized).font(.system(size: 12)).foregroundColor(.quiet).fixedSize(horizontal: false, vertical: true).lineLimit(3)
                }
                Spacer(minLength: 0)
            }
            // The buttons of a row of cards stand at the same height.
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Text(stateLine(state)).font(.system(size: 12)).foregroundColor(.quiet).lineLimit(1)
                Spacer(minLength: 4)
                // The buttons keep their words; the line next to them gets shorter instead.
                AppActions(app: app, hub: hub, compact: true).fixedSize()
            }
            .controlSize(.regular).frame(minHeight: 28)
            if let failure = hub.failures[app.id] { FailureLine(app: app, hub: hub, text: failure) }
            ElsewhereLine(app: app, hub: hub)
        }
        .padding(16)
    }

    private func stateLine(_ state: AppState) -> String {
        // Next to the bar there is only room for the version.
        if hub.activity[app.id] != nil {
            switch state {
            case .notInstalled(let release): return L("Version %@", release.version)
            case .update(let old, let release): return L("Version %@ → %@", old, release.version)
            default: return AppState.line(state)
            }
        }
        switch state {
        case .notInstalled(let release): return AppState.line(state) + (release.size > 0 ? " · " + Diagnostics.bytes(Int64(release.size)) : "")
        default: return AppState.line(state)
        }
    }
}

/// The name on a card. The whole card can be clicked; this is the button for VoiceOver and the keyboard.
private struct CardName: View {
    let app: CatalogApp
    let size: CGFloat

    var body: some View {
        Button { Navigation.shared.show(app) } label: { Text(app.name).familyHeading(size).lineLimit(1) }
            .buttonStyle(.plain).accessibilityHint(L("Show more about %@", app.name))
    }
}

extension AppState {
    /// One short line about it, for under an app.
    static func line(_ state: AppState) -> String {
        func date(_ release: GitHub.Release) -> String { release.date.map { " · " + $0.day } ?? "" }
        switch state {
        case .checking: return L("Looking on GitHub…")
        case .notChecked: return L("Not looked for a version yet")
        case .comingSoon: return L("Not published yet. Come back soon!")
        case .notInstalled(let release): return L("Version %@", release.version) + date(release)
        case .upToDate(let version), .installed(let version): return L("Version %@", version)
        case .update(let old, let release): return L("Version %@ → %@", old, release.version) + date(release)
        case .tooOld(let system): return L("Needs macOS %@ or newer", system)
        case .unreachable: return L("GitHub could not be reached")
        case .workingCopy(let version): return (version.map { L("Version %@", $0) + " · " } ?? "") + L("Nuviko keeps its hands off")
        }
    }
}

struct StateBadge: View {
    let state: AppState
    @Environment(\.style) private var style

    var body: some View {
        switch state {
        case .update: Tag(text: L("Update"), colour: style.accentColor)
        case .comingSoon: Tag(text: L("Coming soon"), colour: .purple)
        case .upToDate, .installed: Tag(text: L("Installed"), colour: .green)
        case .tooOld: Tag(text: L("Needs a newer macOS"), colour: .orange)
        case .workingCopy: Label(L("Working copy"), systemImage: "hammer.fill").font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(Color.orange.opacity(0.22)))
            .help(L("A build of your own outside the Applications folder. Nuviko does not install over it, update it or remove it."))
        default: EmptyView()
        }
    }
}

struct Tag: View {
    let text: String
    let colour: Color

    var body: some View {
        Text(text).font(.system(size: 10, weight: .semibold)).padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(colour.opacity(0.22))).foregroundColor(.primary)
    }
}

/// What went wrong last time, in plain words, with a way to try again.
struct FailureLine: View {
    let app: CatalogApp
    @ObservedObject var hub: Hub
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.notice)
            Text(text).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(L("Try again")) { Task { await hub.tryAgain(app) } }.controlSize(.small).disabled(hub.activity[app.id] != nil)
        }
    }
}

/// Install, open, update and the rest, for one app. Shows the progress while something happens.
struct AppActions: View {
    let app: CatalogApp
    @ObservedObject var hub: Hub
    /// On a card: the less common things go in a menu.
    var compact = false
    /// On a small card: a shorter bar, so the words of the app stay whole.
    var narrow = false
    @Local private var asksRemove = false
    @Local private var showsNotes = false
    @ObservedObject private var online = NuvikoOnline.shared

    var body: some View {
        HStack(spacing: 8) {
            if let activity = hub.activity[app.id] { progress(activity) } else { buttons(hub.state(app)) }
        }
        .confirmationDialog(L("Remove %@?", app.name), isPresented: $asksRemove) {
            Button(L("Remove the app, keep my settings")) { Task { await hub.remove(app, withSettings: false) } }
            Button(L("Remove the app and its settings"), role: .destructive) { Task { await hub.remove(app, withSettings: true) } }
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            Text(L("%@ goes to the Trash, so you can take it back out. Your settings and files stay on this Mac, unless you remove them too.", app.name))
        }
    }

    @ViewBuilder private func buttons(_ state: AppState) -> some View {
        switch state {
        case .notInstalled(let release):
            if !compact { notesButton(release) }
            Button(L("Install")) { Task { await hub.install(app) } }.buttonStyle(.familyMain).disabled(!online.isOnline)
        case .update(_, let release):
            // On a card three buttons do not fit: what is new is on the app's page and on the updates page.
            if !compact { notesButton(release) }
            Button(L("Open")) { hub.open(app) }
            Button(L("Update")) { Task { await hub.install(app) } }.buttonStyle(.familyMain).disabled(!online.isOnline)
        case .upToDate, .installed:
            // On cards the colour is kept for what needs you: an update or something to install.
            if compact {
                more
                Button(L("Open")) { hub.open(app) }
            } else {
                Button(L("Remove…")) { asksRemove = true }
                Button(L("Open")) { hub.open(app) }.buttonStyle(.familyMain)
            }
        // A build of the maker: only open it or show it, nothing that changes it.
        case .workingCopy:
            Button(L("Show in Finder")) { hub.showInFinder(app) }
            Button(L("Open")) { hub.open(app) }.buttonStyle(.familyMain)
        // Not out yet: there may be no page on GitHub at all, so no link that goes nowhere.
        case .comingSoon: EmptyView()
        case .notChecked:
            Button(L("Check now")) { Task { await hub.check() } }.disabled(!online.isOnline)
        case .tooOld, .unreachable, .checking:
            Button(L("On GitHub")) { NSWorkspace.shared.open(app.page) }
        }
    }

    /// The less common things, in a menu so the card stays calm.
    private var more: some View {
        Menu {
            Button(L("Show in Finder")) { hub.showInFinder(app) }
            Button(L("On GitHub")) { NSWorkspace.shared.open(app.page) }
            Button(L("Report a problem")) { NSWorkspace.shared.open(app.newIssuePage) }
            Divider()
            Button(L("Remove…")) { asksRemove = true }
        } label: { Image(systemName: "ellipsis") }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help(L("More")).accessibilityLabel(L("More"))
    }

    private func notesButton(_ release: GitHub.Release) -> some View {
        Button(L("What's new")) { showsNotes = true }
            .popover(isPresented: $showsNotes, arrowEdge: .bottom) { ReleaseNotes(name: app.name, release: release) }
    }

    @ViewBuilder private func progress(_ activity: Activity) -> some View {
        switch activity {
        case .downloading(let part):
            UpdateBar(part: part, width: narrow ? 70 : 120)
            // The percentage already tells enough on a small card.
            if !narrow || !AppSettings.shared.values.uiLook.progress.showsPercent { Text(L("Downloading…")).font(.system(size: 12)).foregroundColor(.quiet) }
        case .installing: UpdateBar(part: nil, width: 80); Text(L("Installing…")).font(.system(size: 12)).foregroundColor(.quiet)
        case .quitting: UpdateBar(part: nil, width: 80); Text(L("Closing %@…", app.name)).font(.system(size: 12)).foregroundColor(.quiet)
        case .removing: UpdateBar(part: nil, width: 80); Text(L("Removing…")).font(.system(size: 12)).foregroundColor(.quiet)
        }
    }
}

/// What a release says about itself on GitHub.
struct ReleaseNotes: View {
    let name: String
    let release: GitHub.Release

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(name) \(release.version)").font(.system(size: 15, weight: .semibold))
            ScrollView {
                Text(Self.text(release.notes)).font(.system(size: 13)).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
            .frame(maxHeight: 320)
            if let page = release.page { Button(L("Read on GitHub")) { NSWorkspace.shared.open(page) }.buttonStyle(.link) }
        }
        .padding(16).frame(width: 380)
    }

    /// Only bold, links and so on are drawn; the marks for headings, lists and quotes become plain text. `short` is for a few
    /// lines in a list: without the headings and the quotes around the news.
    static func text(_ notes: String, short: Bool = false) -> AttributedString {
        var lines: [String] = []
        for raw in notes.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces), indent = String(raw.prefix { $0 == " " })
            let isHeading = line.hasPrefix("#") && line.drop { $0 == "#" }.hasPrefix(" "), isQuote = line.hasPrefix(">")
            if line.hasPrefix("![") || line.hasPrefix("<!--") || (short && (isHeading || isQuote || line.isEmpty)) { continue }
            if line.count >= 3, line.allSatisfy({ $0 == "-" }) { if !short { lines.append("") } }
            else if isHeading { lines.append("**" + line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "**", with: "") + "**") }
            else if isQuote { lines.append(line.drop { $0 == ">" }.trimmingCharacters(in: .whitespaces)) }
            else if line.hasPrefix("- ") || line.hasPrefix("* ") { lines.append(indent + "• " + line.dropFirst(2)) }
            else { lines.append(raw) }
        }
        let trimmed = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return AttributedString(L("No notes for this version.")) }
        return (try? AttributedString(markdown: trimmed, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(trimmed)
    }
}

/// Your own order of the apps, by dragging, and which ones you see.
struct ArrangeSheet: View {
    @ObservedObject var hub: Hub
    @ObservedObject var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let hidden = Set(settings.values.hiddenApps)
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Arrange the apps")).font(.headline)
            Note(L("Drag to change the order. Hidden apps are not in the library and on Home; installed ones still get their updates."))
            List {
                ForEach(hub.ordered) { app in
                    HStack(spacing: 10) {
                        Image(systemName: "line.3.horizontal").foregroundColor(.quiet)
                        AppIconView(app: app, installed: hub.installed[app.id], size: 26)
                        Text(app.name).foregroundColor(hidden.contains(app.id) ? .quiet : .primary)
                        Spacer()
                        Button { toggle(app.id) } label: {
                            Image(systemName: hidden.contains(app.id) ? "eye.slash" : "eye").frame(width: 22)
                        }
                        .buttonStyle(.borderless)
                        .help(hidden.contains(app.id) ? L("Show %@", app.name) : L("Hide %@", app.name))
                        .accessibilityLabel(hidden.contains(app.id) ? L("Show %@", app.name) : L("Hide %@", app.name))
                    }
                    .padding(.vertical, 2)
                }
                .onMove { from, to in
                    var ids = hub.ordered.map(\.id)
                    ids.move(fromOffsets: from, toOffset: to)
                    settings.change { $0.appOrder = ids }
                }
            }
            .frame(minHeight: 260)
            HStack {
                Button(L("Usual order")) { settings.change { $0.appOrder = []; $0.hiddenApps = [] } }
                    .disabled(settings.values.appOrder.isEmpty && settings.values.hiddenApps.isEmpty)
                Spacer()
                Button(L("Done")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20).frame(width: 420, height: 440)
    }

    private func toggle(_ id: String) {
        settings.change { values in
            if let index = values.hiddenApps.firstIndex(of: id) { values.hiddenApps.remove(at: index) } else { values.hiddenApps.append(id) }
        }
    }
}
