import SwiftUI

/// The first page, and for most people the only one: how things stand, your apps with one button each, and the apps you
/// do not have yet with a picture.
struct HomePage: View {
    @ObservedObject var hub: Hub
    @ObservedObject private var navigation = Navigation.shared
    // Your order and hidden apps.
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var nuviko = Updates.shared
    @Environment(\.style) private var style
    @Local private var arranging = false

    var body: some View {
        if let id = navigation.detail, let app = hub.apps.first(where: { $0.id == id }) {
            AppDetailPage(app: app, hub: hub)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    HomeHeader(hub: hub, arranging: $arranging).tourSpot(.summary)
                    VStack(alignment: .leading, spacing: 26) {
                        yourApps
                        discover
                    }
                    .tourSpot(.list)
                    hiddenApps
                }
                .padding(.horizontal, 24).padding(.vertical, 6).frame(maxWidth: 1100).frame(maxWidth: .infinity)
            }
            .sheet(isPresented: $arranging) { ArrangeSheet(hub: hub, settings: settings) }
        }
    }

    // MARK: Your apps

    @ViewBuilder private var yourApps: some View {
        let apps = hub.yours, showsNuviko = nuviko.available != nil || nuviko.state == .installing
        if !apps.isEmpty || showsNuviko {
            VStack(spacing: 0) {
                if showsNuviko { NuvikoRow() }
                ForEach(Array(apps.enumerated()), id: \.element.id) { index, app in
                    if index > 0 || showsNuviko { Divider().opacity(0.6).padding(.horizontal, 16) }
                    AppRow(app: app, hub: hub, arranging: $arranging)
                }
            }
            .background(style.shape().fill(Color(nsColor: style.box)))
            .clipShape(style.shape())
            .overlay(style.shape().strokeBorder(Color(nsColor: style.border), lineWidth: 1))
        }
    }

    // MARK: Not here yet

    @ViewBuilder private var discover: some View {
        let new = hub.notHere
        if !new.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                // At the first start the title above already says it.
                if !hub.isWelcoming { Heading(L("Not on this Mac yet")) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 270), spacing: 16)], alignment: .leading, spacing: 16) {
                    ForEach(new) { app in AppTile(app: app, hub: hub) }
                }
                InstallAllRow(hub: hub)
            }
        }
    }

    @ViewBuilder private var hiddenApps: some View {
        let hidden = hub.apps.count - hub.arranged.count
        if hidden > 0 {
            Button(hidden == 1 ? L("1 app is hidden. Show…") : L("%d apps are hidden. Show…", hidden)) { arranging = true }
                .buttonStyle(.link).font(.system(size: 12)).frame(maxWidth: .infinity, alignment: .center)
        }
    }
}

extension Hub {
    /// The list on Home: updates first, the rest in your own order, so every app stays where you expect it.
    var yours: [CatalogApp] {
        let here = arranged.filter { installed[$0.id] != nil || workingCopies[$0.id] != nil }
        return here.filter { state($0).isUpdate } + here.filter { !state($0).isUpdate }
    }
    var notHere: [CatalogApp] { arranged.filter { installed[$0.id] == nil && workingCopies[$0.id] == nil } }
}

// MARK: - How things stand

/// The title of Home says what matters now, instead of "Home".
struct HomeStatus: Equatable {
    var isOnline = true, isRenewing = false, isChecking = false, wasChecked = true, failed = false, hasApps = true
    /// Names of the apps that are being installed, updated or removed, and of those with an update.
    var busy: [String] = [], updates: [String] = []

    var title: String {
        if isRenewing { return L("Nuviko is being updated") }
        if busy.count == 1 { return L("Busy with %@…", busy[0]) }
        if busy.count > 1 { return L("Busy with %d apps…", busy.count) }
        if !isOnline { return L("You are offline") }
        if updates.count == 1 { return L("%@ has an update", updates[0]) }
        if updates.count > 1 { return L("%d updates are ready", updates.count) }
        if !hasApps { return L("Pick your first app") }
        if isChecking && !wasChecked { return L("Looking for new versions…") }
        // Without an answer there may be updates we do not know of.
        if failed { return L("GitHub could not be reached") }
        return wasChecked ? L("Everything is up to date") : L("Your apps")
    }
}

private struct HomeHeader: View {
    @ObservedObject var hub: Hub
    @Binding var arranging: Bool
    @ObservedObject private var online = NuvikoOnline.shared
    @ObservedObject private var nuviko = Updates.shared

    var body: some View {
        let status = HomeStatus(isOnline: online.isOnline, isRenewing: nuviko.state == .installing, isChecking: hub.isChecking, wasChecked: hub.lastCheck != nil,
                                failed: hub.lastCheckFailed, hasApps: !hub.isWelcoming || !hub.workingCopies.isEmpty,
                                busy: hub.apps.filter { hub.activity[$0.id] != nil }.map(\.name),
                                updates: (nuviko.available == nil ? [] : [AppInfo.name]) + hub.updates.map(\.name))
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(status.title).familyHeading(29).lineLimit(2).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                // The time goes on while the window stays open.
                TimelineView(.periodic(from: .now, by: 30)) { _ in Text(detail(status)).font(.system(size: 13)).foregroundColor(.quiet).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 12)
            HStack(spacing: 8) {
                if hub.isChecking { ProgressView().controlSize(.small) }
                if status.hasApps {
                    Button { arranging = true } label: { Image(systemName: "arrow.up.arrow.down") }
                        .help(L("Put the apps in your own order, or hide apps")).accessibilityLabel(L("Arrange the apps"))
                }
                Button(L("Check now")) { Task { await hub.check() } }.disabled(hub.isChecking || status.isRenewing || !online.isOnline)
                if hub.allowedUpdates.count > 1 {
                    Button(L("Update all (%d)", hub.allowedUpdates.count)) { Task { await hub.updateAll() } }
                        .buttonStyle(.familyMain).disabled(!hub.activity.isEmpty || !online.isOnline)
                }
            }
            .padding(.top, 5)
        }
    }

    private func detail(_ status: HomeStatus) -> String {
        if status.isRenewing { return L("Nuviko starts again by itself.") }
        if !status.isOnline { return L("Installing and updating work again once you are online. Your apps work as usual.") }
        if !status.hasApps { return L("Free, without an account, and easy to remove again.") }
        let count = hub.installed.count
        let have = count == 0 ? L("No apps of the family on this Mac yet") : count == 1 ? L("1 app on this Mac") : L("%d apps on this Mac", count)
        guard let last = hub.lastCheck else { return have }
        return have + " · " + L("checked %@", last.ago)
    }
}

// MARK: - One app you have

/// Icon, name, one line and one button, at the same place for every app. A click on the row opens the page of the app.
private struct AppRow: View {
    let app: CatalogApp
    @ObservedObject var hub: Hub
    @Binding var arranging: Bool
    @Local private var isHovered = false
    @Local private var showsNotes = false

    var body: some View {
        let state = hub.state(app)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                AppIconView(app: app, installed: hub.installed[app.id] ?? hub.workingCopies[app.id], size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 7) {
                        // The whole row can be clicked; this is the button for VoiceOver and the keyboard.
                        Button { Navigation.shared.show(app) } label: { Text(app.name).familyHeading(16).lineLimit(1) }
                            .buttonStyle(.plain).accessibilityHint(L("Show more about %@", app.name))
                        if case .workingCopy = state { StateBadge(state: state) }
                    }
                    HStack(spacing: 6) {
                        TimelineView(.periodic(from: .now, by: 30)) { _ in Text(line(state)).font(.system(size: 13)).foregroundColor(.quiet).lineLimit(1) }
                        if case .update(_, let release) = state {
                            Button(L("What's new")) { showsNotes = true }.buttonStyle(.link).font(.system(size: 13)).fixedSize()
                                .popover(isPresented: $showsNotes, arrowEdge: .bottom) { ReleaseNotes(name: app.name, release: release) }
                        }
                    }
                }
                Spacer(minLength: 8)
                AppActions(app: app, hub: hub, inRow: true).fixedSize()
            }
            if let failure = hub.failures[app.id] { FailureLine(app: app, hub: hub, text: failure) }
            ElsewhereLine(app: app, hub: hub)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(Color.primary.opacity(isHovered ? 0.035 : 0))
        .contentShape(Rectangle())
        .onTapGesture { Navigation.shared.show(app) }
        .onHover { isHovered = $0 }
        .contextMenu {
            Button(L("Open")) { hub.open(app) }
            Button(L("Show more about %@", app.name)) { Navigation.shared.show(app) }
            Button(L("Arrange the apps")) { arranging = true }
        }
    }

    private func line(_ state: AppState) -> String {
        switch state {
        case .update(_, let release): return ReleaseNotes.firstLine(release.notes).map { release.version + ": " + $0 } ?? L("Version %@ is ready", release.version)
        case .upToDate, .installed: return hub.lastUsed[app.id].map { L("Opened %@", $0.ago) } ?? L("Not opened yet")
        default: return AppState.line(state)
        }
    }
}

/// Nuviko itself, only when it has something to update.
private struct NuvikoRow: View {
    @ObservedObject private var updates = Updates.shared
    @ObservedObject private var online = NuvikoOnline.shared
    @ObservedObject private var hub = Hub.shared
    @Local private var showsNotes = false

    var body: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 48, height: 48).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(AppInfo.name).familyHeading(16)
                HStack(spacing: 6) {
                    if let release = updates.available {
                        Text(ReleaseNotes.firstLine(release.notes).map { release.version + ": " + $0 } ?? L("Version %@ is ready", release.version)).font(.system(size: 13)).foregroundColor(.quiet).lineLimit(1)
                        Button(L("What's new")) { showsNotes = true }.buttonStyle(.link).font(.system(size: 13)).fixedSize()
                            .popover(isPresented: $showsNotes, arrowEdge: .bottom) { ReleaseNotes(name: AppInfo.name, release: release) }
                    } else {
                        Text(updates.part != nil ? L("Downloading… %d%%", Int((updates.part ?? 0) * 100)) : L("Installing…")).font(.system(size: 13)).foregroundColor(.quiet).monospacedDigit()
                    }
                }
            }
            Spacer(minLength: 8)
            if updates.state == .installing {
                UpdateBar(part: updates.part)
            } else if let release = updates.available {
                Button { updates.install(release) } label: { Text(Updater.canInstall ? L("Update") : L("Go to download")).frame(minWidth: 62) }
                    .buttonStyle(.familyMain).disabled(!hub.activity.isEmpty || !online.isOnline)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }
}

// MARK: - One app you do not have

/// A picture of what it does, so you know what you get before you install it.
private struct AppTile: View {
    let app: CatalogApp
    @ObservedObject var hub: Hub
    @Environment(\.style) private var style
    @Local private var isHovered = false

    var body: some View {
        let state = hub.state(app)
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.aspectRatio(1200 / 560, contentMode: .fit).overlay { AppPreview(app: app) }.clipped()
                .overlay(Color.white.opacity(isHovered ? 0.08 : 0)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    AppIconView(app: app, installed: nil, size: 38)
                    VStack(alignment: .leading, spacing: 1) {
                        Button { Navigation.shared.show(app) } label: { Text(app.name).familyHeading(15).lineLimit(1) }
                            .buttonStyle(.plain).accessibilityHint(L("Show more about %@", app.name))
                        Text(line(state)).font(.system(size: 12)).foregroundColor(.quiet).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    AppActions(app: app, hub: hub, inRow: true).fixedSize()
                }
                .frame(minHeight: 40)
                if let failure = hub.failures[app.id] { FailureLine(app: app, hub: hub, text: failure) }
                ElsewhereLine(app: app, hub: hub)
            }
            .padding(.horizontal, 12).padding(.vertical, 11)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: style.box))
        .clipShape(style.shape())
        .overlay(style.shape().strokeBorder(Color(nsColor: style.border), lineWidth: 1))
        .contentShape(style.shape())
        .onTapGesture { Navigation.shared.show(app) }
        .onHover { isHovered = $0 }
        .help(L("Show more about %@", app.name))
    }

    /// What it is for; only when it cannot be installed now, why not.
    private func line(_ state: AppState) -> String {
        switch state {
        case .notInstalled: return app.slogan.localized
        case .checking where hub.activity[app.id] == nil: return app.slogan.localized
        default: return AppState.line(state)
        }
    }
}

/// The picture that comes with Nuviko, also without internet. A newer app that has none gets its icon on its own colour.
private struct AppPreview: View {
    let app: CatalogApp

    var body: some View {
        if let image = AppIcons.preview(app) {
            Image(nsImage: image).resizable().interpolation(.high).scaledToFill()
        } else {
            LinearGradient(colors: app.colours.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing).opacity(0.55)
                .overlay(AppIconView(app: app, installed: nil, size: 72))
        }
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
            .padding(.top, 2)
        }
    }
}
