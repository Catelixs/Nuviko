import SwiftUI

/// The updates: what is ready, how it goes, what happened before, and how Nuviko should look for them.
struct UpdatesPage: View {
    @ObservedObject var hub: Hub
    @ObservedObject var settings: AppSettings

    var body: some View {
        ScrollView {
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
                    Note(L("Only apps that are not open at that moment, so nothing stops while you use it. Every app keeps its settings."))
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
                    ForEach(hub.history.prefix(30)) { entry in
                        HStack(spacing: 10) {
                            Image(systemName: entry.succeeded ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundColor(entry.succeeded ? .green : .red)
                            Text(entry.from.map { "\(entry.name) \($0) → \(entry.to)" } ?? L("%@ %@ installed", entry.name, entry.to)).font(.system(size: 13))
                            if !entry.succeeded { Text(L("did not work")).font(.system(size: 12)).foregroundColor(.secondary) }
                            Spacer()
                            Text(entry.date.day + " " + entry.date.time).font(.system(size: 12)).foregroundColor(.secondary)
                        }
                    }
                }
            }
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
                    Text(ReleaseNotes.text(release.notes)).font(.system(size: 12)).lineLimit(3).foregroundColor(.secondary)
                    if let failure = hub.failures[app.id] { FailureLine(app: app, hub: hub, text: failure) }
                }
                Spacer(minLength: 8)
                AppActions(app: app, hub: hub)
            }
        }
    }
}
