import SwiftUI

/// For the makers: every app on GitHub and on this Mac at a glance.
struct OverviewPage: View {
    @ObservedObject var hub: Hub
    @ObservedObject var projects: Projects
    @ObservedObject var settings: AppSettings
    @Environment(\.style) private var style

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                totals
                OwnDownloadsRow(projects: projects)
                GrowthSection(hub: hub, projects: projects)
                Heading(title: L("Apps")) {
                    if projects.isLoading { ProgressView().controlSize(.small) }
                    Button(L("Refresh")) { Task { await hub.check(); await projects.refresh() } }.disabled(projects.isLoading).controlSize(.small)
                }
                VStack(spacing: 10) { ForEach(hub.apps) { row($0) } }
                if let problem = projects.problem { Note(problem) }
                DownloadsSection(hub: hub, projects: projects)
                GoingBackSection(hub: hub, projects: projects)
                folder
            }
            .padding(.horizontal, 24).padding(.vertical, 6).frame(maxWidth: 1100).frame(maxWidth: .infinity)
        }
        .task { if projects.stats.isEmpty { await projects.refresh() } }
    }

    // MARK: Totals

    private var totals: some View {
        let stats = projects.stats.values
        let toRelease = hub.apps.filter { isAhead($0) }.count
        return HStack(spacing: 12) {
            tile(L("Downloads, also updates"), stats.reduce(0) { $0 + $1.downloads }.formatted(), "arrow.down.circle.fill",
                 note: DownloadHistory.shared.added(within: 7).map { L("+%d this week", $0) },
                 help: L("GitHub counts downloads, not people: every new version counts again, and updates from inside an app count too, also your own. Nuviko itself is not in this number."))
            tile(L("Published apps"), "\(hub.releases.count) / \(hub.apps.count)", "shippingbox.fill")
            tile(L("Open issues"), stats.reduce(0) { $0 + $1.openIssues }.formatted(), "exclamationmark.bubble.fill")
            tile(L("Stars"), stats.reduce(0) { $0 + $1.stars }.formatted(), "star.fill")
            tile(L("Ready to publish"), "\(toRelease)", "paperplane.fill", highlighted: toRelease > 0)
        }
    }

    private func tile(_ title: String, _ value: String, _ icon: String, highlighted: Bool = false, note: String? = nil, help: String = "") -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon).font(.system(size: 12)).foregroundColor(highlighted ? style.accentColor : .secondary)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(projects.stats.isEmpty && projects.isLoading ? "…" : value).font(.system(size: 24, weight: .bold)).monospacedDigit()
                if let note { Text(note).font(.system(size: 11)).foregroundColor(.green).lineLimit(1).minimumScaleFactor(0.7) }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(style.shape().fill(Color(nsColor: style.box)))
        .overlay(style.shape().strokeBorder(highlighted ? style.accentColor.opacity(0.7) : Color(nsColor: style.border), lineWidth: highlighted ? 2 : 1))
        .help(help)
    }

    // MARK: One app

    /// The source on this Mac has a newer version than GitHub.
    private func isAhead(_ app: CatalogApp) -> Bool {
        guard let local = projects.local[app.id]?.version else { return false }
        // Without an answer from GitHub it is not known.
        guard let published = hub.releases[app.id]?.version else { return hub.unpublished.contains(app.id) }
        return GitHub.isNewer(local, than: published)
    }

    private func row(_ app: CatalogApp) -> some View {
        let release = hub.releases[app.id], stats = projects.stats[app.id], local = projects.local[app.id]
        let here = hub.versions[app.id]
        return HStack(alignment: .center, spacing: 12) {
            AppIconView(app: app, installed: hub.installed[app.id], size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name).font(.system(size: 14, weight: .semibold))
                Text(app.repository).font(.system(size: 11)).foregroundColor(.secondary)
            }
            .frame(minWidth: 84, maxWidth: 120, alignment: .leading).layoutPriority(1)
            column(L("On GitHub"), release.map { "v\($0.version)" } ?? (hub.unpublished.contains(app.id) ? L("Nothing yet") : "?"), release?.date.map { $0.ago })
            column(L("On this Mac"), here.map { "v\($0)" } ?? "–", here == nil ? nil : here == release?.version ? L("newest") : L("older"))
            column(L("Source"), local?.version.map { "v\($0)" } ?? "–", sourceNote(app, local), warn: isAhead(app), width: 190)
            column(L("Downloads"), stats.map { $0.downloads.formatted() } ?? "…", release.map { release in L("%d of this version", stats?.versions.first { $0.version == release.version }?.downloads ?? release.downloads) })
            column(L("Issues"), stats.map { "\($0.openIssues)" } ?? "…", stats.map { L("%d stars", $0.stars) }, warn: (stats?.openIssues ?? 0) > 0)
            Spacer(minLength: 0)
            Menu {
                Button(L("Releases")) { NSWorkspace.shared.open(app.releasesPage) }
                Button(L("Issues")) { NSWorkspace.shared.open(app.issuesPage) }
                Button(L("On GitHub")) { NSWorkspace.shared.open(app.page) }
                if let local {
                    Divider()
                    Button(L("Show project in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([local.folder]) }
                }
            } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help(L("More")).accessibilityLabel(L("More"))
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(style.shape().fill(Color(nsColor: style.box)))
        .overlay(style.shape().strokeBorder(Color(nsColor: style.border), lineWidth: 1))
    }

    private func sourceNote(_ app: CatalogApp, _ local: Projects.Local?) -> String? {
        guard let local else { return settings.values.projectsFolder == nil ? nil : L("not found") }
        var parts: [String] = []
        if isAhead(app) { parts.append(L("not published")) }
        if let changes = local.changes, changes > 0 { parts.append(changes == 1 ? L("1 change") : L("%d changes", changes)) }
        if let unpushed = local.unpushed, unpushed > 0 { parts.append(L("%d to push", unpushed)) }
        if parts.isEmpty, let date = local.lastCommit { parts.append(date.ago) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func column(_ title: String, _ value: String, _ note: String?, warn: Bool = false, width: Double = 108) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 10, weight: .medium)).foregroundColor(.secondary).textCase(.uppercase)
            Text(value).font(.system(size: 13, weight: .semibold)).monospacedDigit().lineLimit(1).truncationMode(.middle)
            Text(note ?? " ").font(.system(size: 11)).foregroundColor(warn ? .orange : .secondary).lineLimit(1).help(note ?? "")
        }
        // Shrinks with the window; a note that does not fit shows in full when you point at it.
        .frame(minWidth: 64, maxWidth: width, alignment: .leading)
    }

    // MARK: Projects folder

    private var folder: some View {
        Panel {
            Row(L("Projects folder")) {
                HStack(spacing: 8) {
                    if let path = settings.values.projectsFolder {
                        Text((path as NSString).abbreviatingWithTildeInPath).foregroundColor(.secondary).lineLimit(1).truncationMode(.middle)
                    }
                    Button(settings.values.projectsFolder == nil ? L("Choose…") : L("Change…")) { projects.chooseFolder() }
                }
            }
            Note(L("Nuviko looks in this folder for the source of each app, and shows its version and what is not on GitHub yet. Only read, nothing is changed."))
        }
    }
}

/// Leaves the maker's own downloads out of the counts: GitHub counts every download and cannot tell who it was.
struct OwnDownloadsRow: View {
    @ObservedObject var projects: Projects
    @ObservedObject private var own = OwnDownloads.shared
    @Local private var asks = false

    var body: some View {
        let mine = projects.stats.values.reduce(0) { $0 + $1.mine }
        HStack(spacing: 8) {
            Image(systemName: "person.crop.circle.badge.minus").foregroundColor(.secondary)
            Text(mine == 0 ? L("Every download counts, also your own tests and installs.") : L("Without %d downloads of your own.", mine))
                .font(.system(size: 12)).foregroundColor(.secondary)
            Spacer()
            Button(L("These were all mine…")) { asks = true }.disabled(projects.raw.isEmpty)
            if !own.isEmpty { Button(L("Count them again")) { own.forget() } }
        }
        .controlSize(.small)
        .confirmationDialog(L("Were all downloads until now your own?"), isPresented: $asks) {
            Button(L("Yes, leave them out")) { own.markAllAsMine(projects.raw) }
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            Text(L("GitHub counts every download and cannot tell who it was. From now on Nuviko only shows downloads of others. Installs and updates through Nuviko on this Mac are left out by themselves. You can always count them again."))
        }
    }
}


/// Do people go back to an older version after an update? Only GitHub's totals per version.
struct GoingBackSection: View {
    @ObservedObject var hub: Hub
    @ObservedObject var projects: Projects
    @ObservedObject private var goingBack = GoingBack.shared

    var body: some View {
        let apps = hub.apps.filter { projects.stats[$0.id] != nil }
        if !apps.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Heading(title: L("Back to an older version")) { EmptyView() }
                Panel(spacing: 8) {
                    ForEach(apps) { app in
                        let stat = projects.stats[app.id]
                        let total = goingBack.count(app.id, stat)
                        HStack(spacing: 10) {
                            AppIconView(app: app, installed: hub.installed[app.id], size: 22)
                            Text(app.name).font(.system(size: 13, weight: .semibold)).frame(width: 90, alignment: .leading)
                            Text(total == 0 ? L("Nobody went back") : total == 1 ? L("1 download of an older version")
                                 : L("%d downloads of an older version", total))
                                .font(.system(size: 13)).foregroundColor(total == 0 ? .secondary : .primary)
                            Spacer()
                            Text(goingBack.perVersion(app.id, stat).prefix(3).map { "v\($0.version): \($0.count)" }.joined(separator: " · "))
                                .font(.system(size: 12)).foregroundColor(.secondary)
                        }
                    }
                    Note(L("Downloads of a version while a newer one was already out, counted from now on with GitHub's totals per version. Nothing about people. Going back with “Put it back” needs no download and is not counted; your own downloads are left out."))
                }
            }
        }
    }
}
