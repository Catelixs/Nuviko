import SwiftUI

/// Everything about one app: what it does, pictures, versions, and installing or removing it.
struct AppDetailPage: View {
    let app: CatalogApp
    @ObservedObject var hub: Hub
    @ObservedObject private var online = NuvikoOnline.shared
    @Environment(\.style) private var style
    @Local private var versions: [GitHub.Release]?
    /// GitHub gave no answer: that is something else than an app without versions.
    @Local private var historyFailed = false
    @Local private var asksRestore = false
    /// Pictures that did not load. Kept here, because the row of pictures itself is gone when none of them loaded.
    @Local private var failedPictures: Set<URL> = []

    var body: some View {
        let state = hub.state(app)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Button { Navigation.shared.detail = nil } label: { Label(L("Home"), systemImage: "chevron.left") }.buttonStyle(.link)
                HStack(alignment: .top, spacing: 18) {
                    AppIconView(app: app, installed: hub.installed[app.id], size: 112)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) { Text(app.name).familyHeading(30); StateBadge(state: state) }
                        Text(app.slogan.localized).font(.system(size: 15, weight: .medium))
                        Text(AppState.line(state)).font(.system(size: 12)).foregroundColor(.quiet)
                        AppActions(app: app, hub: hub).controlSize(.large).padding(.top, 6)
                        if let failure = hub.failures[app.id] { FailureLine(app: app, hub: hub, text: failure).padding(.top, 4) }
                        ElsewhereLine(app: app, hub: hub).padding(.top, 4)
                    }
                    Spacer(minLength: 0)
                }
                if !app.screenshotURLs.isEmpty { Screenshots(urls: app.screenshotURLs, fallback: app.fallbackScreenshotURLs, name: app.name, failed: $failedPictures) }
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 16) {
                        SettingsGroup(L("About %@", app.name)) {
                            Text(app.summary.localized).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
                            if !app.features.localized.isEmpty {
                                VStack(alignment: .leading, spacing: 6) {
                                    ForEach(app.features.localized, id: \.self) { line in
                                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                                            Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundColor(style.accentColor)
                                            Text(line).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                }
                            }
                        }
                        if hub.installed[app.id] != nil { safety }
                        history
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    SettingsGroup(L("Details")) { details(state) }.frame(width: 300)
                }
            }
            .padding(.horizontal, 24).padding(.vertical, 6).frame(maxWidth: 1100).frame(maxWidth: .infinity)
        }
        .task(id: app.id) { await load() }
        // Back online: what could not be loaded comes by itself.
        .onChange(of: online.isOnline) { isOnline in
            guard isOnline else { return }
            failedPictures = []
            if historyFailed { Task { await loadHistory() } }
        }
    }

    // MARK: Facts

    @ViewBuilder private func details(_ state: AppState) -> some View {
        let release = hub.releases[app.id]
        fact(L("Newest version"), release?.version ?? (state == .comingSoon ? L("Coming soon") : "–"))
        if let date = release?.date { fact(L("Last update"), date.day) }
        if let size = release?.size, size > 0 { fact(L("Download"), Diagnostics.bytes(Int64(size))) }
        if hub.installed[app.id] != nil {
            fact(L("On this Mac"), hub.versions[app.id].map { L("Version %@", $0) } ?? "–")
            if let size = hub.sizes[app.id] { fact(L("Size on this Mac"), Diagnostics.bytes(size)) }
        } else if let size = app.expectedSize {
            fact(L("Size on this Mac"), L("about %@", Diagnostics.bytes(size)))
        }
        fact(L("Needs"), L("macOS %@ or newer", app.minimumSystem))
        fact(L("Price"), L("Free and open source"))
        if state != .comingSoon {
            Divider()
            Button(L("On GitHub")) { NSWorkspace.shared.open(app.page) }.buttonStyle(.link)
            Button(L("Report a problem")) { NSWorkspace.shared.open(app.newIssuePage) }.buttonStyle(.link)
        }
        if hub.installed[app.id] != nil { Button(L("Show in Finder")) { hub.showInFinder(app) }.buttonStyle(.link) }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).font(.system(size: 12)).foregroundColor(.quiet)
            Spacer()
            Text(value).font(.system(size: 12, weight: .medium)).multilineTextAlignment(.trailing)
        }
    }

    // MARK: Versions

    private var history: some View {
        SettingsGroup(L("Version history")) {
            if historyFailed {
                if online.isOnline {
                    Row(L("GitHub could not be reached")) { Button(L("Try again")) { failedPictures = []; Task { await loadHistory() } } }
                } else {
                    OfflineNotice(.other(en: "The older versions show again once you are online.", nl: "De oudere versies staan hier weer zodra je online bent."), dutch: Translations.language == "nl")
                }
            } else if let versions {
                if versions.isEmpty {
                    Note(hub.state(app) == .comingSoon ? L("Not published yet. Come back soon!") : L("No versions could be found."))
                } else {
                    ForEach(Array(versions.prefix(10).enumerated()), id: \.offset) { index, release in
                        if index > 0 { Divider() }
                        VersionRow(release: release, isOpen: index == 0, app: app, hub: hub)
                    }
                    if versions.count > 10 { Button(L("All versions on GitHub")) { NSWorkspace.shared.open(app.releasesPage) }.buttonStyle(.link) }
                }
            } else {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Note(L("Looking on GitHub…")) }
            }
        }
    }

    /// Going back when an update does not work out.
    private var safety: some View {
        let kept = Installer.previous(app.name, besides: hub.versions[app.id]), held = AppSettings.shared.values.held[app.id]
        return SettingsGroup(L("If something goes wrong")) {
            if let kept {
                Row(L("Previous version: %@", kept.version)) {
                    Button(L("Put it back")) { asksRestore = true }.explained(L("Go back to the version you had before the last update, without internet. Your settings stay.")).disabled(hub.activity[app.id] != nil)
                }
                Note(L("Nuviko keeps the version from before the last update on this Mac. Putting it back takes a moment and needs no internet; your settings stay."))
            } else {
                Note(L("After the next update, Nuviko keeps the version from before it here, so you can go back with one click. Older versions are in the version history below."))
            }
            if let held {
                Divider()
                Row(L("Stays on version %@", held)) { Button(L("Update by itself again")) { hub.release(app) }.explained(L("Let Nuviko put in new versions of %@ again", app.name)) }
                Note(L("You went back to an older version, so Nuviko does not update this app by itself until you say so."))
            }
        }
        .confirmationDialog(L("Put back %@ %@?", app.name, kept?.version ?? ""), isPresented: $asksRestore) {
            Button(L("Put it back")) { Task { await hub.restorePrevious(app) } }
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            Text(L("%@ closes for a moment. The version you have now is kept, so you can go forward again too.", app.name))
        }
    }

    private func load() async {
        await loadHistory()
    }

    private func loadHistory() async {
        (versions, historyFailed) = (nil, false)
        do {
            let found = try await GitHub.history(app.repository, diskImage: app.diskImage)
            if !Task.isCancelled { versions = found }
        } catch {
            // Another page meanwhile: that one asks for itself.
            guard !Task.isCancelled else { return }
            historyFailed = true
            Log.warning(.update, "Version history could not be loaded", app: app.id, detail: Log.describe(error))
        }
    }
}

private struct VersionRow: View {
    let release: GitHub.Release
    let app: CatalogApp
    @ObservedObject var hub: Hub
    @Local var isOpen: Bool
    @Local private var asks = false

    init(release: GitHub.Release, isOpen: Bool, app: CatalogApp, hub: Hub) {
        self.release = release
        self.app = app
        self.hub = hub
        _isOpen = Local(initialValue: isOpen)
    }

    private var isOlder: Bool { hub.versions[app.id].map { GitHub.isNewer($0, than: release.version) } ?? false }

    /// Another version than the one on this Mac, that can be checked.
    private var canInstall: Bool {
        hub.installed[app.id] != nil && hub.versions[app.id] != release.version && !release.digest.isEmpty && app.runsOnThisMac
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { isOpen.toggle() } label: {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).rotationEffect(.degrees(isOpen ? 90 : 0)).foregroundColor(.quiet)
                    Text(L("Version %@", release.version)).font(.system(size: 13, weight: .semibold))
                    if release.isPrerelease { Tag(text: "Beta", colour: .orange) }
                    Spacer()
                    if hub.versions[app.id] == release.version { Tag(text: L("On this Mac"), colour: .green) }
                    if let date = release.date { Text(date.day).font(.system(size: 12)).foregroundColor(.quiet) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityValue(isOpen ? L("Unfolded") : L("Folded"))
            .confirmationDialog(L("Install %@ %@?", app.name, release.version), isPresented: $asks) {
                Button(L("Install this version")) { Task { await hub.install(app, version: release) } }
                Button(L("Cancel"), role: .cancel) {}
            } message: {
                Text(isOlder ? L("An older version can sometimes not read everything a newer one saved. Nuviko keeps the version you have now, and does not update this app by itself until you say so.")
                             : L("Nuviko checks it in the same way as every update."))
            }
            if isOpen && canInstall {
                Button(isOlder ? L("Go back to this version…") : L("Install this version…")) { asks = true }
                    .controlSize(.small).padding(.leading, 18).disabled(hub.activity[app.id] != nil)
            }
            if isOpen {
                Text(ReleaseNotes.text(release.notes)).font(.system(size: 12)).foregroundColor(.quiet).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 18)
            }
        }
    }
}

/// Pictures of the app, from its own page on GitHub. When one cannot be loaded, it is left out.
private struct Screenshots: View {
    let urls: [URL]
    var fallback: [URL] = []
    let name: String
    @Binding var failed: Set<URL>
    @Environment(\.style) private var style

    var body: some View {
        // A picture that does not load is replaced by the English one at the same place, or left out.
        let shown = urls.indices.compactMap { i -> URL? in
            if !failed.contains(urls[i]) { return urls[i] }
            guard i < fallback.count, !failed.contains(fallback[i]) else { return nil }
            return fallback[i]
        }.reduce(into: [URL]()) { if !$0.contains($1) { $0.append($1) } }
        if !shown.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Array(shown.enumerated()), id: \.element) { index, url in
                        WebPicture(url: url) { phase in
                            switch phase {
                            case .shown(let image):
                                Button { NSWorkspace.shared.open(url) } label: {
                                    Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                                        .clipShape(style.shape(0.6))
                                        .overlay(style.shape(0.6).strokeBorder(Color(nsColor: style.border), lineWidth: 1))
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain).help(L("Open larger"))
                                .accessibilityLabel(L("Picture %d of %@", index + 1, name)).accessibilityHint(L("Open larger"))
                            case .failed:
                                Color.clear.frame(width: 1).onAppear { failed.insert(url) }
                            case .loading:
                                style.shape(0.6).fill(Color(nsColor: style.box)).frame(width: 340).overlay(ProgressView().controlSize(.small))
                            }
                        }
                        .frame(height: 230)
                    }
                }
            }
        }
    }
}

/// A picture from GitHub. SwiftUI's AsyncImage cannot show SVG, which the sharp pictures of the apps are.
struct WebPicture<Content: View>: View {
    let url: URL
    @ViewBuilder let content: (WebPicturePhase) -> Content
    @Local private var phase = WebPicturePhase.loading

    var body: some View {
        content(phase).task(id: url) {
            phase = .loading
            let answer = try? await URLSession.shared.data(from: url)
            // Scrolled away or closed: not a picture that is missing.
            guard !Task.isCancelled else { return }
            phase = answer.flatMap { WebPicturePhase.picture($0.0, status: ($0.1 as? HTTPURLResponse)?.statusCode ?? 0) }.map(WebPicturePhase.shown) ?? .failed
        }
    }
}

enum WebPicturePhase {
    case loading, shown(NSImage), failed

    /// Nothing for a page that is not there, something that is no picture, or something far too big or long.
    static func picture(_ data: Data, status: Int) -> NSImage? {
        guard status == 200, data.count < 20_000_000, let image = NSImage(data: data), (0.1...10).contains(image.size.width / image.size.height) else { return nil }
        return image
    }
}
