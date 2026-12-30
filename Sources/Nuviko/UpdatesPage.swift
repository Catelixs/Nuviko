import SwiftUI

/// The updates: what is ready, how it goes, what happened before, and how Nuviko should look for them.
struct UpdatesPage: View {
    @ObservedObject var hub: Hub
    @ObservedObject var settings: AppSettings

    var body: some View {
        FindablePage {
            VStack(alignment: .leading, spacing: 18) {
                UpdateSummary(hub: hub)
                NuvikoUpdateRow()
                let ready = hub.apps.filter { hub.state($0).isUpdate }
                if !ready.isEmpty {
                    SettingsGroup(L("Ready to update")) {
                        ForEach(Array(ready.enumerated()), id: \.element.id) { index, app in
                            if index > 0 { Divider() }
                            UpdateRow(app: app, hub: hub)
                        }
                    }
                }
                let held = hub.apps.filter { settings.values.held[$0.id] != nil && hub.installed[$0.id] != nil }
                if !held.isEmpty {
                    SettingsGroup(L("Put back")) {
                        ForEach(held) { app in
                            Row(L("%@ stays on version %@", app.name, settings.values.held[app.id] ?? "")) {
                                Button(L("Update by itself again")) { hub.release(app) }
                            }
                        }
                        Note(L("You went back to an older version, so Nuviko does not update these apps by itself. Updating by hand still works."))
                    }
                }
                SettingsGroup(L("Automatic")) {
                    SwitchRow(L("Look for new versions every day"), Binding(get: { settings.values.checksForUpdates }, set: { on in settings.change { $0.checksForUpdates = on } }))
                    SwitchRow(L("Install updates by itself"), Binding(get: { settings.values.updatesAutomatically }, set: { on in settings.change { $0.updatesAutomatically = on } }))
                        .disabled(!settings.values.checksForUpdates)
                    Note(L("Only apps that are closed at that moment, so nothing stops while you use it. Apps that are always on, such as your wallpaper or cursor, wait for your click, and so does Nuviko itself. It works while Nuviko is running; every app keeps its settings."))
                }
                history
            }
            .padding(.horizontal, 24).padding(.vertical, 6).frame(maxWidth: 900).frame(maxWidth: .infinity)
        }
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 8) {
            Heading(title: L("History")) {
                if !hub.history.isEmpty { Button(L("Clear")) { hub.clearHistory() }.controlSize(.small) }
            }
            Panel(spacing: 8) {
                if hub.history.isEmpty {
                    Note(L("Nothing installed or updated with Nuviko yet."))
                } else {
                    ForEach(hub.history.prefix(30)) { entry in HistoryRow(entry: entry, hub: hub) }
                }
            }
        }
    }
}

/// One line of the history. The last update of an app gets a way back, for when the new version does not work out.
private struct HistoryRow: View {
    let entry: HistoryEntry
    @ObservedObject var hub: Hub
    @Local private var asks = false

    /// Only the newest line of this app, an update that worked, while that version is still here and the one before is kept.
    private var canGoBack: Bool {
        guard entry.succeeded, let from = entry.from, GitHub.isNewer(entry.to, than: from),
              hub.history.first(where: { $0.app == entry.app })?.id == entry.id,
              hub.versions[entry.app] == entry.to, Installer.previous(entry.name, besides: entry.to)?.version == from,
              hub.apps.contains(where: { $0.id == entry.app }) else { return false }
        return true
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: entry.succeeded ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundColor(entry.succeeded ? .green : .red)
            Text(entry.from.map { "\(entry.name) \($0) → \(entry.to)" } ?? L("%@ %@ installed", entry.name, entry.to)).font(.system(size: 13))
            if !entry.succeeded { Text(L("did not work")).font(.system(size: 12)).foregroundColor(.secondary) }
            Spacer()
            if canGoBack, let from = entry.from {
                Button(L("Put back %@…", from)) { asks = true }
                    .controlSize(.small).disabled(hub.activity[entry.app] != nil)
                    .help(L("Does the new version not work well? Go back to the version you had, without internet. Your settings stay."))
            }
            Text(entry.date.day + " " + entry.date.time).font(.system(size: 12)).foregroundColor(.secondary)
        }
        .confirmationDialog(L("Put back %@ %@?", entry.name, entry.from ?? ""), isPresented: $asks) {
            Button(L("Put it back")) { if let app = hub.apps.first(where: { $0.id == entry.app }) { Task { await hub.restorePrevious(app) } } }
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            Text(L("%@ closes for a moment. The version you have now is kept, so you can go forward again too.", entry.name))
        }
    }
}

private struct UpdateRow: View {
    let app: CatalogApp
    @ObservedObject var hub: Hub

    var body: some View {
        if case let .update(old, release) = hub.state(app) {
            HStack(alignment: .top, spacing: 12) {
                AppIconView(app: app, installed: hub.installed[app.id], size: 48)
                VStack(alignment: .leading, spacing: 4) {
                    Text(app.name).font(.system(size: 14, weight: .semibold))
                    Text([L("Version %@ → %@", old, release.version), release.size > 0 ? Diagnostics.bytes(Int64(release.size)) : nil, release.date?.day]
                        .compactMap { $0 }.joined(separator: " · ")).font(.system(size: 12)).foregroundColor(.secondary)
                    Text(ReleaseNotes.text(release.notes, short: true)).font(.system(size: 12)).lineLimit(3).foregroundColor(.secondary)
                    if let failure = hub.failures[app.id] { FailureLine(app: app, hub: hub, text: failure) }
                }
                Spacer(minLength: 8)
                AppActions(app: app, hub: hub)
            }
        }
    }
}
