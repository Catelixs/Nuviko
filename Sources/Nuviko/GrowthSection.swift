import Charts
import SwiftUI

/// For the makers: is it growing, does the promotion work, does the page convince, do the updates arrive. For all apps
/// together or for one. Only totals that GitHub counts itself and Nuviko writes down per day; nobody can be recognised.
struct GrowthSection: View {
    @ObservedObject var hub: Hub
    @ObservedObject var projects: Projects
    @ObservedObject private var downloads = DownloadHistory.shared
    @ObservedObject private var visits = TrafficHistory.shared
    @Environment(\.style) private var style
    /// Nil for all apps together.
    @Local private var chosen: String?

    private var apps: [CatalogApp] { hub.apps.filter { projects.stats[$0.id] != nil && !(projects.stats[$0.id]?.versions.isEmpty ?? true) } }
    private var hasToken: Bool { GitHubToken.value != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Heading(title: L("Growth")) {
                Picker(L("Growth"), selection: $chosen) {
                    Text(L("All apps")).tag(String?.none)
                    ForEach(apps) { Text($0.name).tag(Optional($0.id)) }
                }
                .labelsHidden().fixedSize()
            }
            HStack(spacing: 12) {
                weekTile
                visitorsTile
                convinceTile
                newestTile
            }
            chart
        }
    }

    // MARK: 1. Is it growing?

    private var weekTile: some View {
        let week = downloads.added(chosen, within: 7)
        let fortnight = downloads.added(chosen, within: 14)
        let before = fortnight.flatMap { total in week.map { total - $0 } }
        var note = L("Compared with last week after 14 days of counting")
        var good: Bool?
        if let week, let before {
            if before == 0 { note = week > 0 ? L("Last week: none") : L("Same as last week") }
            else {
                let change = Double(week - before) / Double(before)
                note = L("%@ compared with last week", (change >= 0 ? "+" : "") + change.formatted(.percent.precision(.fractionLength(0))))
                good = change >= 0
            }
        }
        return tile(L("Downloads this week"), week.map { "+\($0.formatted())" } ?? "–", "arrow.down.circle.fill", note: note, good: good)
    }

    // MARK: 2. Does the promotion work?

    private var visitorsTile: some View {
        let seen = visits.visitors(chosen, last: 7)
        let referrers = (chosen.map { [projects.stats[$0]?.traffic].compactMap { $0 } } ?? projects.stats.values.compactMap(\.traffic))
            .flatMap(\.referrers)
        // The same website can come from several apps.
        let sources = Dictionary(referrers.map { ($0.name, $0.visitors) }, uniquingKeysWith: +)
        let best = sources.max { $0.value < $1.value }
        let note = !hasToken && seen == nil ? L("Needs a GitHub token")
            : best.map { L("Most from %@ (%d in 14 days)", $0.key, $0.value) } ?? L("No websites known yet")
        return tile(L("Visitors this week"), seen.map { $0.formatted() } ?? "–", "person.2.fill", note: note)
    }

    // MARK: 3. Does the page convince?

    private var convinceTile: some View {
        let seen = visits.visitors(chosen, last: 7), got = downloads.added(chosen, within: 7)
        var value = "–", note = hasToken || seen != nil ? L("Known after a week of counting") : L("Needs a GitHub token")
        if let seen, let got, seen > 0 {
            let share = Double(got) / Double(seen)
            value = share > 1 ? "> 100%" : share.formatted(.percent.precision(.fractionLength(0)))
            note = L("%d downloads, %d visitors", got, seen)
        }
        return tile(L("Visitors who download"), value, "hand.thumbsup.fill", note: note,
                    help: L("Downloads this week compared with visitors of the GitHub page. Updates through Nuviko count as downloads too, so it can be more than 100%."))
    }

    // MARK: 4. Do the updates arrive?

    private var newestTile: some View {
        let candidates = (chosen.map { [$0] } ?? apps.map(\.id)).compactMap { id in projects.stats[id]?.versions.first.map { (id, $0) } }
        guard let (id, version) = candidates.max(by: { ($0.1.date ?? .distantPast) < ($1.1.date ?? .distantPast) }) else {
            return tile(L("Newest version"), "–", "sparkle.magnifyingglass", note: L("Nothing published yet"))
        }
        let name = hub.apps.first { $0.id == id }?.name ?? id
        var parts = [version.date.map { L("out %@", $0.ago) }].compactMap { $0 }
        if let date = version.date, let since = downloads.added(id, since: date), since > 0 {
            parts.append(L("%@ of all downloads since then", (Double(version.downloads) / Double(since)).formatted(.percent.precision(.fractionLength(0)))))
        }
        return tile(chosen == nil ? L("Newest: %@ %@", name, version.version) : L("Newest: %@", version.version),
                    version.downloads.formatted(), "shippingbox.fill", note: parts.joined(separator: " · "),
                    help: L("Downloads of the newest version. Updates through Nuviko count too, so this shows how fast a fix reaches people."))
    }

    // MARK: Chart

    private var chart: some View {
        let got = downloads.perDay(chosen).suffix(30), seen = visits.perDay(chosen).suffix(30)
        return Panel(spacing: 8) {
            if got.count + seen.count < 2 {
                Note(L("Nuviko writes down the downloads and visitors every day. After a few days you see here how they grow."))
            } else {
                Chart {
                    ForEach(Array(seen), id: \.date) {
                        BarMark(x: .value(L("Day"), $0.date, unit: .day), y: .value(L("Visitors"), $0.visitors))
                            .foregroundStyle(by: .value(L("Kind"), L("Visitors")))
                    }
                    ForEach(Array(got), id: \.date) {
                        LineMark(x: .value(L("Day"), $0.date, unit: .day), y: .value(L("Downloads"), $0.downloads))
                            .foregroundStyle(by: .value(L("Kind"), L("Downloads"))).interpolationMethod(.monotone)
                        PointMark(x: .value(L("Day"), $0.date, unit: .day), y: .value(L("Downloads"), $0.downloads))
                            .foregroundStyle(by: .value(L("Kind"), L("Downloads"))).symbolSize(18)
                    }
                }
                .chartForegroundStyleScale([L("Visitors"): Color.secondary.opacity(0.35), L("Downloads"): style.accentColor])
                .chartLegend(position: .top, alignment: .leading)
                .frame(height: 160)
            }
            Note(L("Only totals that GitHub counts itself, kept on this Mac. Nuviko and the apps send nothing, and nobody can be recognised in these numbers."))
        }
    }

    private func tile(_ title: String, _ value: String, _ icon: String, note: String, good: Bool? = nil, help: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon).font(.system(size: 12)).foregroundColor(.secondary).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            Text(projects.stats.isEmpty && projects.isLoading ? "…" : value).font(.system(size: 22, weight: .bold)).monospacedDigit().lineLimit(1)
            Text(note).font(.system(size: 11)).foregroundColor(good == true ? .green : good == false ? .orange : .secondary)
                .lineLimit(3).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(style.shape().fill(Color(nsColor: style.box)))
        .overlay(style.shape().strokeBorder(Color(nsColor: style.border), lineWidth: 1))
        .help(help ?? note)
    }
}
