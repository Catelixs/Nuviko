import SwiftUI

// The part of the settings about updates. The updates themselves are on Home.

/// How Nuviko looks for new versions.
struct UpdateSwitches: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        SwitchRow(L("Look for new versions every day"), Binding(get: { settings.values.checksForUpdates }, set: { on in settings.change { $0.checksForUpdates = on } }),
                  help: L("Asks GitHub once a day whether there are new versions. Off, only when you click Check now."))
        SwitchRow(L("Install updates by itself"), Binding(get: { settings.values.updatesAutomatically }, set: { on in settings.change { $0.updatesAutomatically = on } }),
                  help: L("Puts in new versions without asking, only of apps that are closed"))
            .disabled(!settings.values.checksForUpdates)
        Note(L("Only apps that are closed at that moment, so nothing stops while you use it. Apps that are always on, such as your wallpaper or cursor, wait for your click, and so does Nuviko itself. It works while Nuviko is running; every app keeps its settings."))
    }
}

/// Apps that stay on an older version until you say so.
struct PutBack: View {
    @ObservedObject var hub: Hub
    @ObservedObject var settings: AppSettings

    var body: some View {
        let held = hub.apps.filter { settings.values.held[$0.id] != nil && hub.installed[$0.id] != nil }
        if !held.isEmpty {
            SettingsGroup(L("Put back")) {
                ForEach(held) { app in
                    Row(L("%@ stays on version %@", app.name, settings.values.held[app.id] ?? "")) {
                        Button(L("Update by itself again")) { hub.release(app) }.explained(L("Let Nuviko put in new versions of %@ again", app.name))
                    }
                }
                Note(L("You went back to an older version, so Nuviko does not update these apps by itself. Updating by hand still works."))
            }
        }
    }
}

struct UpdateHistory: View {
    @ObservedObject var hub: Hub
    @Local private var showsAll = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Heading(title: L("History")) {
                if !hub.history.isEmpty { Button(L("Clear")) { hub.clearHistory() }.explained(L("Empty this list. Your apps stay as they are.")).controlSize(.small) }
            }
            Panel(spacing: 8) {
                if hub.history.isEmpty {
                    Note(L("Nothing installed or updated with Nuviko yet."))
                } else {
                    // The last ones are what you look for; the rest does not have to push the other settings away.
                    ForEach(hub.history.prefix(showsAll ? 30 : 4)) { entry in HistoryRow(entry: entry, hub: hub) }
                    if hub.history.count > 4 && !showsAll { Button(L("Show more")) { showsAll = true }.controlSize(.small) }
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
            if !entry.succeeded { Text(L("did not work")).font(.system(size: 12)).foregroundColor(.quiet) }
            Spacer()
            if canGoBack, let from = entry.from {
                Button(L("Put back %@…", from)) { asks = true }
                    .controlSize(.small).disabled(hub.activity[entry.app] != nil)
                    .help(L("Does the new version not work well? Go back to the version you had, without internet. Your settings stay."))
            }
            Text(entry.date.day + " " + entry.date.time).font(.system(size: 12)).foregroundColor(.quiet)
        }
        .confirmationDialog(L("Put back %@ %@?", entry.name, entry.from ?? ""), isPresented: $asks) {
            Button(L("Put it back")) { if let app = hub.apps.first(where: { $0.id == entry.app }) { Task { await hub.restorePrevious(app) } } }
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            Text(L("%@ closes for a moment. The version you have now is kept, so you can go forward again too.", entry.name))
        }
    }
}
