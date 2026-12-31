import SwiftUI

/// The first page: what needs attention, your apps one click away, and what is new. A welcome before the first app.
struct HomePage: View {
    @ObservedObject var hub: Hub
    // Your order and hidden apps.
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.style) private var style

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if hub.isWelcoming {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("Welcome to Nuviko")).font(.system(size: 24, weight: .bold))
                        Text(L("All apps of the family in one place: install them, open them and keep them up to date.")).font(.system(size: 13)).foregroundColor(.secondary)
                    }
                }
                notices
                UpdateSummary(hub: hub).tourSpot(.summary)
                // Before the first app the card above already says so.
                if !hub.installed.isEmpty { yourApps }
                discover
            }
            .padding(.horizontal, 24).padding(.vertical, 6).frame(maxWidth: 1100).frame(maxWidth: .infinity)
        }
    }

    // MARK: Needs attention

    /// Only what went wrong; no technical details here.
    @ViewBuilder private var notices: some View {
        // An app that is not there yet says it on its own card, under Discover.
        let failed = hub.apps.filter { app in hub.failures[app.id] != nil && !new.contains { $0.id == app.id } }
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
                Note(L("Your apps are hidden. Under Arrange in the App Library you can show them again."))
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 12)], alignment: .leading, spacing: 12) {
                    ForEach(apps) { app in LaunchTile(app: app, hub: hub) }
                }
            }
        }
    }

    // MARK: Discover

    private var new: [CatalogApp] { hub.arranged.filter { hub.installed[$0.id] == nil && hub.workingCopies[$0.id] == nil } }

    @ViewBuilder private var discover: some View {
        if !new.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Heading(L("Discover"))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12)], spacing: 12) {
                    ForEach(new) { app in
                        AppCard(app: app, hub: hub, compact: true)
                    }
                }
            }
        }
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
                // The time goes on while the window stays open.
                TimelineView(.periodic(from: .now, by: 30)) { _ in Text(used(short: true)).font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1) }
            }
            .padding(.vertical, 14).frame(maxWidth: .infinity)
            .background(style.shape().fill(Color(nsColor: style.box)).brightness(isHovered ? 0.04 : 0))
            .overlay(style.shape().strokeBorder(Color(nsColor: style.border), lineWidth: 1))
            .contentShape(style.shape())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(L("Open %@", app.name))
        .accessibilityLabel(app.name).accessibilityValue(used(short: false))
        .contextMenu {
            Button(L("Open")) { hub.open(app) }
            if state.isUpdate { Button(L("Update")) { Task { await hub.install(app) } } }
            Button(L("Show more about %@", app.name)) { Navigation.shared.show(app) }
        }
    }

    /// Short under the icon, a whole sentence for VoiceOver.
    private func used(short: Bool) -> String {
        if case .downloading(let part) = hub.activity[app.id] { return L("Downloading… %d%%", Int(part * 100)) }
        if hub.activity[app.id] != nil { return L("Busy…") }
        if hub.state(app).isUpdate { return L("Update ready") }
        guard let date = hub.lastUsed[app.id] else { return L("Not opened yet") }
        return short ? date.shortAgo : L("Opened %@", date.ago)
    }
}

extension Date {
    /// "5 min ago", for a small spot. Seconds would be old at once.
    var shortAgo: String { (0..<60).contains(Date().timeIntervalSince(self)) ? L("Just now") : formatted(.relative(presentation: .named, unitsStyle: .abbreviated).locale(Translations.locale)) }
}
