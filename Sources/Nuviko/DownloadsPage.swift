import Charts
import SwiftUI

/// On the releases page: how the downloads grow, per version, and the visits GitHub counts. Only totals; nobody can be
/// recognised in them.
struct DownloadsSection: View {
    @ObservedObject var hub: Hub
    @ObservedObject var projects: Projects
    @ObservedObject private var history = DownloadHistory.shared
    @Environment(\.style) private var style

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Heading(L("Downloads"))
            Panel(spacing: 10) {
                let totals = history.totals
                if totals.count >= 2 {
                    Chart(totals, id: \.date) {
                        LineMark(x: .value(L("Day"), $0.date, unit: .day), y: .value(L("Downloads"), $0.downloads)).foregroundStyle(style.accentColor)
                        AreaMark(x: .value(L("Day"), $0.date, unit: .day), y: .value(L("Downloads"), $0.downloads)).foregroundStyle(style.accentColor.opacity(0.15))
                    }
                    .frame(height: 140)
                } else {
                    Note(L("Nuviko writes down the number of downloads every day. After a few days you see here how it grows."))
                }
                HStack(spacing: 18) {
                    added(L("Since yesterday"), history.added(within: 1))
                    added(L("Last 7 days"), history.added(within: 7))
                    added(L("Last 30 days"), history.added(within: 30))
                    Spacer()
                }
            }
            ForEach(hub.apps.filter { !(projects.stats[$0.id]?.versions.isEmpty ?? true) }) { app in
                VersionBars(app: app, versions: projects.stats[app.id]?.versions ?? [], added: history.added(app.id, within: 7))
            }
            TrafficSection(hub: hub, projects: projects)
        }
    }

    private func added(_ title: String, _ count: Int?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 11)).foregroundColor(.secondary)
            Text(count.map { "+\($0.formatted())" } ?? "–").font(.system(size: 16, weight: .semibold)).monospacedDigit()
        }
    }
}

/// The downloads of each version of one app, as bars.
private struct VersionBars: View {
    let app: CatalogApp
    let versions: [GitHub.VersionCount]
    let added: Int?
    @Environment(\.style) private var style
    @Local private var isOpen = false

    var body: some View {
        let most = max(versions.map(\.downloads).max() ?? 1, 1)
        Panel(spacing: 6) {
            Button { isOpen.toggle() } label: {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).rotationEffect(.degrees(isOpen ? 90 : 0)).foregroundColor(.secondary)
                    AppIconView(app: app, installed: Hub.shared.installed[app.id], size: 20)
                    Text(app.name).font(.system(size: 13, weight: .semibold))
                    Text(L("%d versions", versions.count)).font(.system(size: 12)).foregroundColor(.secondary)
                    Spacer()
                    if let added { Text(L("+%d this week", added)).font(.system(size: 12)).foregroundColor(.secondary) }
                    Text(versions.reduce(0) { $0 + $1.downloads }.formatted()).font(.system(size: 13, weight: .semibold)).monospacedDigit()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityValue(isOpen ? L("Unfolded") : L("Folded"))
            if isOpen {
                ForEach(versions) { version in
                    HStack(spacing: 10) {
                        Text("v\(version.version)").font(.system(size: 12, design: .monospaced)).frame(width: 70, alignment: .leading)
                        Text(version.date?.day ?? "").font(.system(size: 11)).foregroundColor(.secondary).frame(width: 90, alignment: .leading)
                        GeometryReader { space in
                            RoundedRectangle(cornerRadius: 3).fill(style.accentColor.opacity(0.7))
                                .frame(width: max(2, space.size.width * Double(version.downloads) / Double(most)))
                        }
                        .frame(height: 10)
                        Text(version.downloads.formatted()).font(.system(size: 12)).monospacedDigit().frame(width: 50, alignment: .trailing)
                    }
                }
            }
        }
    }
}

/// Visits of the repositories, as GitHub counts them. Needs a token.
private struct TrafficSection: View {
    @ObservedObject var hub: Hub
    @ObservedObject var projects: Projects

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Heading(L("Visitors on GitHub (14 days)"))
            if GitHubToken.value == nil {
                Panel(spacing: 6) {
                    Note(L("GitHub counts how many people look at a repository, copy it, and which websites they came from. It only shows that to the owner, so Nuviko needs a token. These are totals: GitHub tells nobody who the visitors are."))
                    Button(L("Add a token in Settings")) { Navigation.shared.tab = .settings }.controlSize(.small)
                }
            } else {
                let rows = hub.apps.compactMap { app in projects.stats[app.id]?.traffic.map { (app, $0) } }
                if rows.isEmpty { Panel { Note(projects.isLoading ? L("Looking on GitHub…") : L("No visits found. Does the token have access to the repositories?")) } }
                ForEach(rows, id: \.0.id) { app, traffic in
                    Panel(spacing: 6) {
                        HStack(spacing: 18) {
                            HStack(spacing: 8) {
                                AppIconView(app: app, installed: hub.installed[app.id], size: 20)
                                Text(app.name).font(.system(size: 13, weight: .semibold))
                            }
                            .frame(width: 130, alignment: .leading)
                            number(L("Views"), traffic.views)
                            number(L("Visitors"), traffic.visitors)
                            number(L("Copies of the code"), traffic.clones)
                            Spacer()
                        }
                        if !traffic.referrers.isEmpty {
                            Text(L("Came from: %@", traffic.referrers.map { "\($0.name) (\($0.visitors))" }.joined(separator: ", ")))
                                .font(.system(size: 11)).foregroundColor(.secondary).lineLimit(2)
                        }
                    }
                }
            }
        }
    }

    private func number(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 11)).foregroundColor(.secondary)
            Text(value.formatted()).font(.system(size: 15, weight: .semibold)).monospacedDigit()
        }
    }
}

/// In the settings of Nuviko.
struct TokenRow: View {
    @Local private var text = ""
    @Local private var has = GitHubToken.value != nil
    @Local private var failed = false

    var body: some View {
        Row(L("GitHub token")) {
            HStack(spacing: 8) {
                if has {
                    Text(L("Saved in the keychain")).foregroundColor(.secondary)
                    Button(L("Remove")) { GitHubToken.save(nil); has = false; Log.info(.app, "GitHub token removed") }
                } else {
                    SecureField(L("Paste a token"), text: $text).frame(width: 200)
                    Button(L("Save")) {
                        failed = !GitHubToken.save(text)
                        has = GitHubToken.value != nil
                        text = ""
                        if has { Log.info(.app, "GitHub token saved") }
                    }.disabled(text.isEmpty)
                }
            }
        }
        if failed { Note(L("The token could not be saved in the keychain.")) }
        Note(L("Optional. A fine-grained token with read access to the repositories (Administration: read for the visits) gives the visitors and 5000 questions an hour instead of 60. Only Nuviko with developer access uses it, only with GitHub."))
    }
}
