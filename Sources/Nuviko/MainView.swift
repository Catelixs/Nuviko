import SwiftUI

/// The window: a sidebar with the pages, the page, and a row with messages.
struct MainView: View {
    @ObservedObject private var hub = Hub.shared
    @ObservedObject private var navigation = Navigation.shared
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var updates = Updates.shared
    @ObservedObject private var tour = Tour.shared
    @ObservedObject private var access = DevAccess.shared
    @ObservedObject private var search = Search.shared
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Local private var mood: WallpaperMood?

    var body: some View {
        let style = Style(settings.values, dark: colorScheme == .dark, mood: mood, solid: isSolid)
        HStack(spacing: 0) {
            Sidebar(hub: hub, navigation: navigation).frame(width: 210)
            VStack(spacing: 0) {
                // Home has a title of its own, that says how things stand.
                HStack {
                    Text(isHome ? "" : navigation.tab.title).familyHeading(25)
                    Spacer()
                    if navigation.tab == .settings || navigation.tab == .look { FindButton() }
                }
                    .padding(.horizontal, 24).frame(height: isHome ? 24 : 56).padding(.top, 8)
                Group {
                    switch navigation.tab {
                    case .home: HomePage(hub: hub)
                    case .look: LookPage(settings: settings)
                    case .settings: SettingsPage(settings: settings, hub: hub)
                    case .developer: DeveloperPage(hub: hub)
                    case .inspector: InspectorPage(hub: hub)
                    case .integrations: IntegrationsPage(hub: hub)
                    case .logs: LogsPage(hub: hub)
                    case .releases: OverviewPage(hub: hub, projects: Projects.shared, settings: settings)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity).tourSpot(.page)
                footer.padding(.horizontal, 24).frame(height: 48)
            }
        }
        .accessibilityHidden(tour.step != nil || search.isOpen)
        .overlay { if search.isOpen { SearchPanel() } }
        .overlayPreferenceValue(TourSpots.self) { TourView(spots: $0) }
        .frame(minWidth: 1060, minHeight: 680)
        .background(ThemeBackground(style: style))
        .environment(\.style, style)
        .familyLook(style.family)
        .tint(style.accentColor)
        // Nothing for the standard letters: a design here would also undo the round headings.
        .fontDesign(settings.values.uiLook.letters == .standard ? nil : settings.values.uiLook.letters.design)
        .ignoresSafeArea()
        .onAppear { WallpaperMood.current { mood = $0 } }
        // A page for developers may have gone when Developer Mode was turned off.
        .onChange(of: settings.values.developerMode) { _ in if !Tab.visible.contains(navigation.tab) { navigation.tab = .settings } }
        .onChange(of: access.isUnlocked) { _ in if !Tab.visible.contains(navigation.tab) { navigation.tab = .settings } }
        // Every text is made again in the new language.
        .id(settings.values.language)
    }

    private var isSolid: Bool {
        #if DEBUG
        // To see it without changing the settings of the Mac.
        if ProcessInfo.processInfo.environment["NUVIKO_SOLID"] == "1" { return true }
        #endif
        return reduceTransparency
    }

    private var isHome: Bool { navigation.tab == .home }

    /// Home has a row for it.
    private var showsOwnUpdate: Bool { !isHome }

    private var footer: some View {
        HStack(spacing: 10) {
            // Something that just happened or went wrong comes first; the news of this version can wait.
            if let message = hub.message {
                Text(message).font(.system(size: 12)).lineLimit(2)
                Button(L("OK")) { hub.message = nil }.controlSize(.small)
            } else if updates.isJustUpdated {
                Text(L("Nuviko is updated to version %@.", AppInfo.version)).font(.system(size: 12))
                OwnNotesButton()
                Button(L("OK")) { updates.isJustUpdated = false }.controlSize(.small)
            } else if AppInfo.isRunningFromDownload {
                Text(L("Tip: drag Nuviko to Applications, so it can keep your apps up to date.")).font(.system(size: 12)).foregroundColor(.notice)
            } else if let release = updates.available, showsOwnUpdate {
                Button(L("A new Nuviko is ready: version %@", release.version)) { navigation.show(.home) }.buttonStyle(.link).font(.system(size: 12))
            } else {
                HStack(spacing: 6) {
                    Text(L("Free and open source. No account, no tracking.")).foregroundColor(.quiet)
                    CoffeeNote(dutch: Translations.language == "nl")
                }.font(.system(size: 12))
            }
            Spacer()
        }
    }
}

/// The pages, with the ones for developers in a part of their own.
private struct Sidebar: View {
    @ObservedObject var hub: Hub
    @ObservedObject private var updates = Updates.shared
    @ObservedObject var navigation: Navigation
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var access = DevAccess.shared
    @Environment(\.style) private var style

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 7) {
                Text(AppInfo.name).familyHeading(18)
                Text(access.isUnlocked ? "Dev" : "Beta").font(.system(size: 10, weight: .semibold)).padding(.horizontal, 5).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 5).fill(access.isUnlocked ? Color.orange.opacity(0.45) : style.accentColor.opacity(0.28)))
            }
            .padding(.horizontal, 10).padding(.top, 48).padding(.bottom, 14)
            ForEach(Tab.forEveryone.filter { $0 != .settings }, id: \.self) { item($0) }
            if AppInfo.showsDeveloper {
                Text(L("Developer").uppercased()).font(.system(size: 10, weight: .semibold)).foregroundColor(.quiet)
                    .padding(.horizontal, 10).padding(.top, 18).padding(.bottom, 4)
                ForEach(Tab.forDevelopers, id: \.self) { item($0) }
            }
            Spacer()
            item(.settings).padding(.bottom, 12)
        }
        .padding(.horizontal, 10)
        .familySide(style.tintsCards ? (FamilyColour.app("nuviko") ?? .clear).opacity(style.dark ? 0.10 : 0.07) : Color(nsColor: style.box).opacity(0.6), fades: !style.tintsCards)
    }

    private func item(_ tab: Tab) -> some View {
        let isOn = navigation.tab == tab
        let count = tab == .home ? hub.updates.count + (updates.available == nil ? 0 : 1) : 0
        return Button { navigation.show(tab) } label: {
            HStack(spacing: 9) {
                Image(systemName: tab.symbol).font(.system(size: 13, weight: .semibold)).foregroundColor(isOn ? style.accentColor : .quiet).frame(width: 18)
                Text(tab.title).font(.system(size: 13, weight: isOn ? .bold : .medium, design: style.headings))
                Spacer()
                if count > 0 {
                    Text("\(count)").font(.system(size: 11, weight: .bold)).foregroundColor(style.onAccent).padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Capsule().fill(style.accentColor))
                }
            }
            .padding(.horizontal, 10).frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(isOn ? style.chosen : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: - Settings

struct SettingsPage: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var hub: Hub
    @Local private var opensAtLogin = LoginItem.isOn
    @Local private var storage: Int64?
    @Local private var kept: Int64?
    @Local private var asksRemoveKept = false
    @ObservedObject private var access = DevAccess.shared
    @Local private var showsAccess = false

    private func bind(_ path: WritableKeyPath<Preferences, Bool>) -> Binding<Bool> {
        Binding(get: { settings.values[keyPath: path] }, set: { new in settings.change { $0[keyPath: path] = new } })
    }

    var body: some View {
        FindablePage {
            VStack(spacing: 18) {
                SettingsGroup(L("General")) {
                    MenuRow(L("Language"), Binding(get: { settings.values.language }, set: { new in settings.change { $0.language = new } }), [("system", L("Like my Mac")), ("en", "English"), ("nl", "Nederlands")],
                            help: L("The language of Nuviko. The other apps have their own."))
                    SwitchRow(L("Open at login"), Binding(get: { opensAtLogin }, set: { on in
                        LoginItem.set(on)
                        opensAtLogin = LoginItem.isOn
                    }), help: L("Starts Nuviko when you log in to your Mac, so it can tell you about new versions"))
                    MenuRow(L("Opens with"), Binding(get: { Tab(rawValue: settings.values.startPage)?.rawValue ?? Tab.home.rawValue }, set: { new in settings.change { $0.startPage = new } }),
                            Tab.visible.filter { $0 != .settings }.map { ($0.rawValue, $0.title) },
                            help: L("The page you see first when you open Nuviko"))
                    MenuRow(L("Menu bar"), Binding(get: { !settings.values.showsMenuIcon ? "off" : settings.values.menuShowsCount ? "count" : "icon" }, set: { new in
                        settings.change { $0.showsMenuIcon = new != "off"; if new != "off" { $0.menuShowsCount = new == "count" } }
                    }), [("count", L("Icon with the number of updates")), ("icon", L("Only the icon")), ("off", L("No icon"))],
                       help: L("The small icon at the top of your screen, to open Nuviko and your apps quickly"))
                    Note(L("Without the icon Nuviko quits when you close the window. Light or dark and the rest of the look are under App style."))
                }
                SettingsGroup(L("Downloads and updates")) {
                    Row(L("New apps go to"), help: L("The folder where Nuviko puts the apps you install")) { Text((Installer.destination.path as NSString).abbreviatingWithTildeInPath).foregroundColor(.quiet) }
                    UpdateSwitches(settings: settings)
                    Note(L("Every download is checked against GitHub before it is installed, and removed right after. Nothing is left behind."))
                }
                PutBack(hub: hub, settings: settings)
                UpdateHistory(hub: hub)
                SettingsGroup(L("Privacy")) {
                    Note(L("Nuviko collects nothing: no account, no statistics, no tracking. It only asks GitHub for the list of apps and their newest versions. Like every website, GitHub sees your IP address."))
                    Row(L("What Nuviko keeps")) { Button(L("Show in Finder")) { showData() }.explained(L("Open the folder with everything Nuviko keeps")) }
                    Note(L("Your settings, the update history and a cache of the answers from GitHub, only on this Mac."))
                }
                SettingsGroup(L("Storage")) {
                    Row(L("Nuviko itself")) {
                        HStack(spacing: 8) {
                            Text(storage.map(Diagnostics.bytes) ?? "…").foregroundColor(.quiet)
                            Button(L("Clear the cache")) { clearCache() }.explained(L("Remove what Nuviko can fetch again. Your settings and the history stay."))
                        }
                    }
                    ForEach(hub.installedApps) { app in
                        Row(app.name) { Text(hub.sizes[app.id].map(Diagnostics.bytes) ?? "…").foregroundColor(.quiet) }
                    }
                    Row(L("Previous versions")) {
                        HStack(spacing: 8) {
                            Text(kept.map(Diagnostics.bytes) ?? "…").foregroundColor(.quiet)
                            Button(L("Remove")) { asksRemoveKept = true }.disabled((kept ?? 0) == 0).explained(L("Free up room. Going back to an earlier version then needs a download."))
                        }
                    }
                    Note(L("One earlier version of each app, so you can go back after an update. Without them going back needs a download."))
                }
                if access.isUnlocked || showsAccess { developer }
                SettingsGroup(L("About")) {
                    Row(L("How it works")) { Button(L("Show me around")) { Tour.shared.start() }.explained(L("The short tour from the first start, once more")) }
                    UpdateSettings()
                    Row(L("Needs")) { Text(L("macOS 13 or newer, Apple Silicon or Intel")).foregroundColor(.quiet) }
                    Row(L("Licence")) { Text("GPL-3.0").foregroundColor(.quiet) }
                    Row(L("Source code")) { Button(L("On GitHub")) { NSWorkspace.shared.open(URL(string: "https://github.com/\(AppInfo.repository)")!) } }
                    Row(L("Questions or problems")) { Button(L("Report a problem")) { NSWorkspace.shared.open(URL(string: "https://github.com/\(AppInfo.repository)/issues/new/choose")!) }.explained(L("Opens a form on GitHub in your browser. Nothing is sent by itself.")) }
                    Row(L("Like the apps?")) { CoffeeButton(dutch: Translations.language == "nl") }
                    Note(L("Everything stays free. This opens Ko-fi in your browser; Nuviko does not keep track of it."))
                    if !access.isUnlocked && !showsAccess {
                        // Quietly here, for the makers and the people they choose.
                        Button(L("Developer access…")) { showsAccess = true }.buttonStyle(.link).font(.system(size: 11)).frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
            .frame(maxWidth: 600).padding(.vertical, 6).frame(maxWidth: .infinity)
        }
        .task { await measure() }
        .confirmationDialog(L("Remove the previous versions?"), isPresented: $asksRemoveKept) {
            Button(L("Remove"), role: .destructive) {
                try? FileManager.default.removeItem(at: Installer.previousVersions)
                Log.info(.app, "Previous versions removed")
                Task { await measure() }
            }
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            Text(L("Then you can only go back to an earlier version with a download from GitHub."))
        }
    }

    private var developer: some View {
        SettingsGroup(L("Developer")) {
            AccessRows(access: access)
            if access.isUnlocked {
                SwitchRow(L("Developer Mode"), bind(\.developerMode), help: L("Shows the pages for the makers of the apps"))
                Note(L("Adds the dashboard, the app inspector, the logs and the releases. Off, Nuviko looks like it does for everyone. Nothing is less safe with it on."))
                SwitchRow(L("Debug lines in the log"), bind(\.logsDebug), help: L("Writes more in the log, to find a problem"))
                TokenRow()
                Row(L("Diagnostic report")) { Button(L("Export…")) { Task { await Diagnostics.export() } }.explained(L("Save a file about your apps that you can read before you share it")) }
            }
            RecoveryRows(access: access)
        }
    }

    private func showData() {
        try? FileManager.default.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
        NSWorkspace.shared.open(AppInfo.support)
    }

    private func clearCache() {
        GitHub.clearCache()
        AppIcons.clearDownloaded()
        Log.info(.app, "Cache cleared")
        hub.message = L("The cache is empty. Nuviko asks GitHub again.")
        Task { await hub.check(); await measure() }
    }

    private func measure() async {
        storage = await Task.detached { Diagnostics.folderSize(AppInfo.support) - Diagnostics.folderSize(Installer.previousVersions) }.value
        kept = await Task.detached { Diagnostics.folderSize(Installer.previousVersions) }.value
    }
}
