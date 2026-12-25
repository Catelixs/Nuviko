import SwiftUI

/// The first page: a welcome, what needs attention, your apps one click away, and what is new.
struct HomePage: View {
    @ObservedObject var hub: Hub
    // Your order and hidden apps.
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var online = NuvikoOnline.shared
    @Environment(\.style) private var style

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("Welcome to Nuviko")).font(.system(size: 24, weight: .bold))
                    Text(L("All apps of the family in one place: install them, open them and keep them up to date.")).font(.system(size: 13)).foregroundColor(.secondary)
                }
                notices
                UpdateSummary(hub: hub).tourSpot(.summary)
                yourApps
                discover
                // Checking and updating mean nothing before the first app; the style and the library are in the sidebar.
                if !hub.installed.isEmpty { actions }
            }
            .padding(.horizontal, 24).padding(.vertical, 6).frame(maxWidth: 1100).frame(maxWidth: .infinity)
        }
    }

    // MARK: Needs attention

    /// Only what went wrong; no technical details here.
    @ViewBuilder private var notices: some View {
        let failed = hub.apps.filter { hub.failures[$0.id] != nil }
        if !failed.isEmpty {
            Panel(spacing: 10) {
                ForEach(failed) { app in
                    HStack(spacing: 10) {
                        AppIconView(app: app, installed: hub.installed[app.id], size: 28)
                        FailureLine(app: app, hub: hub, text: hub.failures[app.id] ?? "")
                    }
                }
            }
        }
    }

    // MARK: Your apps

    private var yourApps: some View {
        let apps = hub.recentlyUsed
        return VStack(alignment: .leading, spacing: 10) {
            Heading(L("Your apps"))
            if apps.isEmpty {
                Panel {
                    Text(L("No apps of the family on this Mac yet")).font(.system(size: 14, weight: .semibold))
                    Note(L("Look in the library and install one with a single click."))
                }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 12)], alignment: .leading, spacing: 12) {
                    ForEach(apps) { app in LaunchTile(app: app, hub: hub) }
                }
            }
        }
    }

    // MARK: Discover

    @ViewBuilder private var discover: some View {
        let new = hub.arranged.filter { hub.installed[$0.id] == nil && hub.workingCopies[$0.id] == nil }
        if !new.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Heading(L("Discover"))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12)], spacing: 12) {
                    ForEach(new) { app in
                        Button { Navigation.shared.show(app) } label: {
                            HStack(spacing: 12) {
                                AppIconView(app: app, installed: nil, size: 48)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) { Text(app.name).font(.system(size: 14, weight: .semibold)); StateBadge(state: hub.state(app)) }
                                    Text(app.slogan.localized).font(.system(size: 12)).foregroundColor(.secondary).lineLimit(2)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").foregroundColor(.secondary)
                            }
                            .padding(12)
                            .background(style.shape().fill(Color(nsColor: style.box)))
                            .overlay(style.shape().strokeBorder(Color(nsColor: style.border), lineWidth: 1))
                            .contentShape(style.shape())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: Quick actions

    private var actions: some View {
        VStack(alignment: .leading, spacing: 10) {
            Heading(L("Quick actions"))
            HStack(spacing: 10) {
                action(L("Check for new versions"), "arrow.clockwise") { Task { await hub.check() } }.disabled(hub.isChecking || !online.isOnline)
                action(L("Update all"), "arrow.down.circle") { Task { await hub.updateAll() } }.disabled(hub.allowedUpdates.isEmpty || !hub.activity.isEmpty || !online.isOnline)
                action(L("Change the style"), "paintpalette") { Navigation.shared.tab = .look }
                action(L("App Library"), "square.grid.2x2") { Navigation.shared.tab = .library }
            }
        }
    }

    private func action(_ title: String, _ icon: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Label(title, systemImage: icon).frame(maxWidth: .infinity) }.controlSize(.large)
    }
}

/// An installed app: a click opens it.
private struct LaunchTile: View {
    let app: CatalogApp
    @ObservedObject var hub: Hub
    @Environment(\.style) private var style
    @Local private var isHovered = false

    var body: some View {
        let state = hub.state(app)
        Button { hub.open(app) } label: {
            VStack(spacing: 6) {
                AppIconView(app: app, installed: hub.installed[app.id], size: 64)
                    .overlay(alignment: .topTrailing) {
                        if state.isUpdate { Circle().fill(style.accentColor).frame(width: 14, height: 14).overlay(Circle().stroke(Color.white, lineWidth: 2)) }
                    }
                Text(app.name).font(.system(size: 13, weight: .semibold))
                Text(used).font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1)
            }
            .padding(.vertical, 14).frame(maxWidth: .infinity)
            .background(style.shape().fill(Color(nsColor: style.box)).brightness(isHovered ? 0.04 : 0))
            .overlay(style.shape().strokeBorder(Color(nsColor: style.border), lineWidth: 1))
            .contentShape(style.shape())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(L("Open %@", app.name))
        .contextMenu {
            Button(L("Open")) { hub.open(app) }
            if state.isUpdate { Button(L("Update")) { Task { await hub.install(app) } } }
            Button(L("Show more about %@", app.name)) { Navigation.shared.show(app) }
        }
    }

    private var used: String {
        if case .downloading(let part) = hub.activity[app.id] { return L("Downloading… %d%%", Int(part * 100)) }
        if hub.activity[app.id] != nil { return L("Busy…") }
        if hub.state(app).isUpdate { return L("Update ready") }
        guard let date = hub.lastUsed[app.id] else { return L("Not opened yet") }
        return L("Opened %@", date.ago)
    }
}
