import SwiftUI
import UniformTypeIdentifiers

/// What the developer pages know about the installed apps. Reading an app is slow, so it happens away from the window.
final class Inspection: ObservableObject {
    static let shared = Inspection()
    @Published private(set) var facts: [String: Diagnostics.AppFacts] = [:]
    @Published private(set) var checks: [String: [Diagnostics.Check]] = [:]
    @Published private(set) var busy: Set<String> = []

    @MainActor func load(_ apps: [CatalogApp]) async {
        for app in apps { await load(app) }
    }

    @MainActor func load(_ app: CatalogApp) async {
        guard let url = Hub.shared.installed[app.id] else { facts[app.id] = nil; checks[app.id] = nil; return }
        guard !busy.contains(app.id) else { return }
        busy.insert(app.id)
        facts[app.id] = await Task.detached { Diagnostics.facts(app, at: url) }.value
        busy.remove(app.id)
    }

    @MainActor func validate(_ app: CatalogApp) async {
        guard let url = Hub.shared.installed[app.id] else { return }
        let release = Hub.shared.releases[app.id]
        busy.insert(app.id)
        let result = await Task.detached { Diagnostics.validate(app, at: url, release: release) }.value
        busy.remove(app.id)
        checks[app.id] = result
        let failed = result.filter { !$0.passed }
        if failed.isEmpty { Log.info(.install, "Installation checked: all \(result.count) checks passed", app: app.id) }
        else { Log.warning(.install, "Installation checked: \(failed.count) of \(result.count) failed", app: app.id, detail: failed.map(\.title).joined(separator: ", ")) }
    }
}

/// A few facts in two columns.
struct FactList: View {
    let facts: [Diagnostics.Fact]

    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 6) {
            ForEach(facts) { fact in
                GridRow {
                    Text(fact.label).font(.system(size: 12)).foregroundColor(.secondary)
                    Text(fact.value).font(.system(size: 12, design: .monospaced)).textSelection(.enabled).lineLimit(2).truncationMode(.middle)
                }
            }
        }
    }
}

// MARK: - Dashboard

struct DeveloperPage: View {
    @ObservedObject var hub: Hub
    @ObservedObject private var inspection = Inspection.shared
    @ObservedObject private var log = Log.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 16) {
                    SettingsGroup(L("This Mac")) { FactList(facts: Diagnostics.system()) }
                    SettingsGroup("Nuviko") { FactList(facts: Diagnostics.nuviko()) }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Heading(title: L("Apps")) {
                        Button(L("Refresh")) { Task { hub.scan(); await inspection.load(hub.apps) } }.controlSize(.small)
                        Button(L("Export diagnostics…")) { Task { await Diagnostics.export() } }.controlSize(.small)
                    }
                    Panel(spacing: 8) { table }
                }
                problems
            }
            .padding(.horizontal, 24).padding(.vertical, 6).frame(maxWidth: 1200).frame(maxWidth: .infinity)
        }
        .task { await inspection.load(hub.apps) }
    }

    private var table: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 8) {
            GridRow {
                ForEach([L("App"), "Bundle ID", L("Installed"), L("Build"), "GitHub", L("Signature"), L("Location"), L("Running")], id: \.self) {
                    Text($0).font(.system(size: 11, weight: .semibold)).foregroundColor(.secondary)
                }
            }
            Divider().gridCellUnsizedAxes(.horizontal)
            ForEach(hub.apps) { app in
                let facts = inspection.facts[app.id], url = hub.installed[app.id]
                GridRow {
                    Button { Navigation.shared.inspected = app.id; Navigation.shared.tab = .inspector } label: {
                        HStack(spacing: 6) { AppIconView(app: app, installed: url, size: 20); Text(app.name).font(.system(size: 12, weight: .semibold)) }
                    }
                    .buttonStyle(.plain).help(L("Inspect %@", app.name))
                    mono(app.bundleID)
                    mono(url == nil ? "–" : facts?.version ?? "…")
                    mono(url == nil ? "–" : facts?.build ?? "…")
                    mono(hub.releases[app.id]?.version ?? (hub.unpublished.contains(app.id) ? L("none") : "?"))
                    mono(url == nil ? "–" : facts?.signature ?? "…")
                    mono(url.map { Log.mask($0.path) } ?? L("not installed"))
                    Circle().fill(facts?.isRunning == true ? Color.green : Color.secondary.opacity(0.3)).frame(width: 8, height: 8)
                }
            }
        }
    }

    private func mono(_ text: String) -> some View {
        Text(text).font(.system(size: 11, design: .monospaced)).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
    }

    private var problems: some View {
        let recent = log.entries.filter { $0.level >= .warning }.suffix(8).reversed()
        return VStack(alignment: .leading, spacing: 8) {
            Heading(title: L("Latest problems")) { Button(L("All logs")) { Navigation.shared.tab = .logs }.controlSize(.small) }
            Panel(spacing: 6) {
                if recent.isEmpty { Note(L("No warnings or errors logged.")) }
                ForEach(Array(recent)) { LogRow(entry: $0, isOpen: false) }
            }
        }
    }
}

// MARK: - Inspector

struct InspectorPage: View {
    @ObservedObject var hub: Hub
    @ObservedObject private var navigation = Navigation.shared
    @ObservedObject private var inspection = Inspection.shared
    @Environment(\.style) private var style

    private var app: CatalogApp? { hub.apps.first { $0.id == navigation.inspected } ?? hub.apps.first }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 4) {
                ForEach(hub.apps) { item in
                    Button { navigation.inspected = item.id } label: {
                        HStack(spacing: 8) {
                            AppIconView(app: item, installed: hub.installed[item.id], size: 22)
                            Text(item.name).font(.system(size: 13))
                            Spacer()
                            if hub.installed[item.id] == nil { Text(L("not installed")).font(.system(size: 10)).foregroundColor(.secondary) }
                        }
                        .padding(.horizontal, 8).padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(item.id == app?.id ? style.accentColor.opacity(0.25) : .clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .frame(width: 190)
            if let app {
                ScrollView { detail(app).padding(.bottom, 12) }
                    .task(id: app.id) { await inspection.load(app) }
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 6)
    }

    @ViewBuilder private func detail(_ app: CatalogApp) -> some View {
        let url = hub.installed[app.id], facts = inspection.facts[app.id], release = hub.releases[app.id]
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                AppIconView(app: app, installed: url, size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.name).font(.system(size: 20, weight: .bold))
                    Text(app.bundleID).font(.system(size: 12, design: .monospaced)).foregroundColor(.secondary).textSelection(.enabled)
                }
                Spacer()
                if inspection.busy.contains(app.id) { ProgressView().controlSize(.small) }
            }
            HStack(spacing: 8) {
                if let url {
                    Button(L("Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                    Button(L("Check installation")) { Task { await inspection.validate(app) } }.disabled(inspection.busy.contains(app.id))
                }
                Button(L("Copy info")) { Task { Diagnostics.copy(await Diagnostics.report(only: app)) } }
                Button(L("Export diagnostics…")) { Task { await Diagnostics.export(only: app) } }
                if facts?.hasSettings == true { Button(L("Settings folder")) { NSWorkspace.shared.open(app.support) } }
            }
            .controlSize(.small)
            if let checks = inspection.checks[app.id], url != nil {
                SettingsGroup(L("Check")) {
                    ForEach(checks) { check in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: check.passed ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundColor(check.passed ? .green : .red)
                            Text(check.title).font(.system(size: 12, weight: .medium))
                            Spacer()
                            Text(check.detail).font(.system(size: 11, design: .monospaced)).foregroundColor(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                    }
                }
            }
            if let url {
                SettingsGroup(L("Installation")) {
                    FactList(facts: [
                        .init(label: L("Version"), value: facts?.version ?? "…"),
                        .init(label: L("Build"), value: facts?.build ?? "…"),
                        .init(label: L("Location"), value: Log.mask(url.path)),
                        .init(label: L("Size"), value: facts.map { Diagnostics.bytes($0.size) } ?? "…"),
                        .init(label: L("Signature"), value: facts?.signature ?? "…"),
                        .init(label: L("Architectures"), value: facts?.architectures.joined(separator: ", ") ?? "…"),
                        .init(label: L("Needs"), value: "macOS " + (facts?.minimumSystem ?? app.minimumSystem)),
                        .init(label: L("Quarantine"), value: facts.map { $0.isQuarantined ? L("Yes") : L("No") } ?? "…"),
                        .init(label: L("Running"), value: facts.map { $0.isRunning ? "PID " + $0.pids.map(String.init).joined(separator: ", ") : L("No") } ?? "…"),
                        .init(label: L("Settings folder"), value: facts.map { $0.hasSettings ? Log.mask(app.support.path) : L("None") } ?? "…"),
                        .init(label: L("Crash reports"), value: facts.map { "\($0.crashReports.count)" } ?? "…")
                    ])
                    if let report = facts?.crashReports.first {
                        Button(L("Show the newest crash report")) { NSWorkspace.shared.activateFileViewerSelecting([report]) }.buttonStyle(.link).font(.system(size: 12))
                    }
                }
                SettingsGroup(L("Permissions (entitlements)")) {
                    if let list = facts?.entitlements, !list.isEmpty {
                        ForEach(list, id: \.self) { Text($0).font(.system(size: 11, design: .monospaced)).textSelection(.enabled) }
                    } else {
                        Note(facts == nil ? "…" : L("None. The app asks macOS when it needs something."))
                    }
                }
            } else {
                Panel { Note(L("%@ is not installed on this Mac.", app.name)) }
            }
            SettingsGroup(L("Configuration")) {
                FactList(facts: [
                    .init(label: L("Repository"), value: app.repository),
                    .init(label: L("Disk image"), value: app.diskImage),
                    .init(label: L("Update channel"), value: L("Stable (newest release on GitHub)")),
                    .init(label: L("Minimum macOS"), value: app.minimumSystem),
                    .init(label: L("Newest release"), value: release.map { "\($0.version)\($0.date.map { " · " + Log.stamp.string(from: $0) } ?? "")" } ?? (hub.unpublished.contains(app.id) ? L("none") : "?")),
                    .init(label: "SHA-256", value: release?.digest ?? "–"),
                    .init(label: L("Download"), value: release.map { "\(Diagnostics.bytes(Int64($0.size))) · \($0.download.absoluteString)" } ?? "–")
                ])
            }
            SettingsGroup(L("Integration")) { LinkFacts(app: app) }
        }
    }
}

// MARK: - Logs

struct LogsPage: View {
    @ObservedObject private var log = Log.shared
    @ObservedObject var hub: Hub
    @Local private var search = ""
    @Local private var level = Log.Level.info
    @Local private var app = "all"
    @Local private var category = "all"
    @Local private var period = 0
    @Local private var open: UUID?
    @Local private var asksClear = false

    private var shown: [Log.Entry] {
        let since: Date = period == 0 ? .distantPast : period == 1 ? Calendar.current.startOfDay(for: Date()) : Date().addingTimeInterval(-7 * 86_400)
        let words = search.lowercased()
        return log.entries.reversed().filter { entry in
            entry.level >= level && entry.date >= since
                && (app == "all" || (app == "nuviko" ? entry.app == nil : entry.app == app))
                && (category == "all" || entry.category.rawValue == category)
                && (words.isEmpty || entry.line.lowercased().contains(words))
        }
    }

    var body: some View {
        let list = shown
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                SearchField(text: $search, prompt: L("Search the logs")).frame(maxWidth: 220)
                Picker(L("Level"), selection: $level) { ForEach(Log.Level.allCases, id: \.self) { Text($0.name).tag($0) } }.frame(width: 150)
                Picker(L("App"), selection: $app) {
                    Text(L("All")).tag("all")
                    Text("Nuviko").tag("nuviko")
                    ForEach(hub.apps) { Text($0.name).tag($0.id) }
                }.frame(width: 150)
                Picker(L("Kind"), selection: $category) {
                    Text(L("All")).tag("all")
                    ForEach(Log.Category.allCases, id: \.self) { Text($0.name).tag($0.rawValue) }
                }.frame(width: 170)
                Picker(L("Period"), selection: $period) {
                    Text(L("All")).tag(0)
                    Text(L("Today")).tag(1)
                    Text(L("7 days")).tag(2)
                }.frame(width: 150)
                Spacer()
            }
            .controlSize(.small)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(list) { entry in
                        LogRow(entry: entry, isOpen: open == entry.id).contentShape(Rectangle())
                            .onTapGesture { open = open == entry.id ? nil : entry.id }
                    }
                }
                .padding(10)
            }
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black.opacity(0.18)))
            .overlay { if list.isEmpty { Note(log.entries.isEmpty ? L("The log is empty.") : L("No lines fit these filters.")) } }
            HStack(spacing: 8) {
                Text(L("%d of %d lines", list.count, log.entries.count)).font(.system(size: 11)).foregroundColor(.secondary)
                Spacer()
                Button(L("Copy")) { Diagnostics.copy(list.reversed().map(\.line).joined(separator: "\n")) }.disabled(list.isEmpty)
                Button(L("Export…")) { export(list) }.disabled(list.isEmpty)
                Button(L("Clear…")) { asksClear = true }.disabled(log.entries.isEmpty)
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 24).padding(.vertical, 6)
        .confirmationDialog(L("Clear the log?"), isPresented: $asksClear) {
            Button(L("Clear"), role: .destructive) { log.clear() }
            Button(L("Cancel"), role: .cancel) {}
        }
    }

    private func export(_ list: [Log.Entry]) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.log]
        panel.nameFieldStringValue = "Nuviko.log"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try list.reversed().map(\.line).joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8) } catch {
            Hub.shared.message = L("The log could not be saved.")
        }
    }
}

struct LogRow: View {
    let entry: Log.Entry
    let isOpen: Bool

    private var colour: Color {
        switch entry.level {
        case .debug: return .secondary
        case .info: return .blue
        case .warning: return .orange
        case .error, .critical: return .red
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: entry.level.symbol).foregroundColor(colour).frame(width: 14)
                Text(Log.stamp.string(from: entry.date)).foregroundColor(.secondary)
                Text(entry.category.rawValue).foregroundColor(.secondary).frame(width: 74, alignment: .leading)
                Text(entry.app ?? "nuviko").foregroundColor(.secondary).frame(width: 64, alignment: .leading)
                Text(entry.message).lineLimit(isOpen ? nil : 1)
                if entry.detail != nil && !isOpen { Image(systemName: "ellipsis.circle").foregroundColor(.secondary) }
            }
            if isOpen, let detail = entry.detail {
                Text(detail).foregroundColor(.secondary).textSelection(.enabled).padding(.leading, 22)
            }
        }
        .font(.system(size: 11, design: .monospaced))
        .padding(.vertical, 2)
    }
}

// MARK: - Integrations

/// Integration Manager: which apps talk with Nuviko, what they can do, and testing that.
struct IntegrationsPage: View {
    @ObservedObject var hub: Hub
    @ObservedObject private var links = Links.shared
    @Local private var asking = false
    @Local private var answer: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Panel(spacing: 6) {
                    Text(L("Nuviko Link %@", Links.version)).font(.system(size: 14, weight: .semibold))
                    Note(L("The apps answer Nuviko through notifications of macOS. Only harmless values go back and forth, such as the name of a theme. Older versions of an app do not answer; they connect after an update."))
                    HStack {
                        Button(L("Ask all apps")) { askAll() }.disabled(asking)
                        if asking { ProgressView().controlSize(.small) }
                        if let answer { Text(answer).font(.system(size: 12)).foregroundColor(.secondary) }
                        Spacer()
                    }.controlSize(.small)
                }
                ForEach(hub.apps) { app in
                    Panel(spacing: 8) {
                        HStack(spacing: 10) {
                            AppIconView(app: app, installed: hub.installed[app.id], size: 32)
                            Text(app.name).font(.system(size: 15, weight: .semibold))
                            Spacer()
                        }
                        LinkFacts(app: app)
                    }
                }
            }
            .padding(.horizontal, 24).padding(.vertical, 6).frame(maxWidth: 900).frame(maxWidth: .infinity)
        }
        .onAppear { links.askAll() }
    }

    /// Asks, waits a moment, and says who answered: an app that is closed cannot answer.
    private func askAll() {
        let start = Date()
        asking = true
        answer = nil
        links.askAll()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            let open = hub.apps.filter { !NSRunningApplication.runningApplications(withBundleIdentifier: $0.bundleID).isEmpty }
            let answered = open.filter { (links.links[$0.bundleID]?.lastContact ?? .distantPast) >= start }
            if open.isEmpty { answer = L("No app of the family is open, so none can answer. Open one and ask again.") }
            else if answered.count == open.count { answer = L("All %d open apps answered.", open.count) + " " + Date().time }
            else {
                let silent = open.filter { app in !answered.contains { $0.id == app.id } }.map(\.name).joined(separator: ", ")
                answer = L("%d of %d open apps answered. No answer from: %@", answered.count, open.count, silent)
            }
            asking = false
        }
    }
}

/// The connection of one app, with a test and a reset.
struct LinkFacts: View {
    let app: CatalogApp
    @ObservedObject private var links = Links.shared
    @Local private var testing = false
    @Local private var result: Bool?

    var body: some View {
        let status = links.status(app), link = links.links[app.bundleID]
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle().fill(colour(status)).frame(width: 9, height: 9)
                Text(status.title).font(.system(size: 13, weight: .medium))
                Spacer()
                if status != .notInstalled {
                    if testing { ProgressView().controlSize(.small) }
                    if let result { Text(result ? L("Answered") : L("No answer")).font(.system(size: 12)).foregroundColor(result ? .green : .orange) }
                    Button(L("Test connection")) {
                        testing = true
                        Task { result = await links.test(app); testing = false }
                    }.disabled(testing)
                    if link != nil { Button(L("Reset")) { links.reset(app); result = nil } }
                }
            }
            .controlSize(.small)
            if let link {
                FactList(facts: [
                    .init(label: L("Interface"), value: "Nuviko Link \(link.link)" + (link.link == Links.version ? "" : " (" + L("Nuviko knows %@", Links.version) + ")")),
                    .init(label: L("Functions"), value: link.features.joined(separator: ", ")),
                    .init(label: L("Theme"), value: link.theme),
                    .init(label: L("Version"), value: "\(link.version) (\(link.build))"),
                    .init(label: L("Last contact"), value: Log.stamp.string(from: link.lastContact))
                ] + (links.waiting[app.bundleID].map { [.init(label: L("Waiting"), value: L("theme %@ when it opens", $0))] } ?? []))
            } else if status == .noLink {
                Note(L("This version does not answer yet. Open it, or update it to a version with Nuviko Link."))
            }
        }
    }

    private func colour(_ status: Links.Status) -> Color {
        switch status {
        case .connected: return .green
        case .closed: return .blue
        case .noLink: return .orange
        case .notInstalled: return .secondary.opacity(0.4)
        case .outside(let isOpen): return isOpen ? .teal : .secondary
        }
    }
}
