import SwiftUI

// The parts about one app, for Home and the page of an app.

struct SearchField: View {
    @Binding var text: String
    let prompt: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundColor(.quiet)
            TextField(prompt, text: $text).textFieldStyle(.plain)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.quiet) }.buttonStyle(.plain).accessibilityLabel(L("Clear"))
            }
        }
        .padding(.horizontal, 9).frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.07)))
    }
}

extension AppState {
    /// One short line about it, for under an app.
    static func line(_ state: AppState) -> String {
        func date(_ release: GitHub.Release) -> String { release.date.map { " · " + $0.day } ?? "" }
        switch state {
        case .checking: return L("Looking on GitHub…")
        case .notChecked: return L("Not looked for a version yet")
        case .comingSoon: return L("Not published yet. Come back soon!")
        case .notInstalled(let release): return L("Version %@", release.version) + date(release)
        case .upToDate(let version), .installed(let version): return L("Version %@", version)
        case .update(let old, let release): return L("Version %@ → %@", old, release.version) + date(release)
        case .tooOld(let system): return L("Needs macOS %@ or newer", system)
        case .unreachable: return L("GitHub could not be reached")
        case .workingCopy(let version): return (version.map { L("Version %@", $0) + " · " } ?? "") + L("Nuviko keeps its hands off")
        }
    }
}

struct StateBadge: View {
    let state: AppState
    @Environment(\.style) private var style

    var body: some View {
        switch state {
        case .update: Tag(text: L("Update"), colour: style.accentColor)
        case .comingSoon: Tag(text: L("Coming soon"), colour: .purple)
        case .upToDate, .installed: Tag(text: L("Installed"), colour: .green)
        case .tooOld: Tag(text: L("Needs a newer macOS"), colour: .orange)
        case .workingCopy: Label(L("Working copy"), systemImage: "hammer.fill").font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(Color.orange.opacity(0.22)))
            .help(L("A build of your own outside the Applications folder. Nuviko does not install over it, update it or remove it."))
        default: EmptyView()
        }
    }
}

struct Tag: View {
    let text: String
    let colour: Color

    var body: some View {
        Text(text).font(.system(size: 10, weight: .semibold)).padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(colour.opacity(0.22))).foregroundColor(.primary)
    }
}

/// What went wrong last time, in plain words, with a way to try again.
struct FailureLine: View {
    let app: CatalogApp
    @ObservedObject var hub: Hub
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.notice)
            Text(text).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(L("Try again")) { Task { await hub.tryAgain(app) } }.explained(L("Do the same again, for example now that you are online")).controlSize(.small).disabled(hub.activity[app.id] != nil)
        }
    }
}

/// Install, open, update and the rest, for one app. Shows the progress while something happens.
struct AppActions: View {
    let app: CatalogApp
    @ObservedObject var hub: Hub
    /// In the list on Home: one button, always as wide, and the rest in the menu.
    var inRow = false
    @Local private var asksRemove = false
    @Local private var showsNotes = false
    @ObservedObject private var online = NuvikoOnline.shared

    var body: some View {
        HStack(spacing: 8) {
            if let activity = hub.activity[app.id] { progress(activity) } else { buttons(hub.state(app)) }
        }
        .confirmationDialog(L("Remove %@?", app.name), isPresented: $asksRemove) {
            Button(L("Remove the app, keep my settings")) { Task { await hub.remove(app, withSettings: false) } }
            Button(L("Remove the app and its settings"), role: .destructive) { Task { await hub.remove(app, withSettings: true) } }
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            Text(L("%@ goes to the Trash, so you can take it back out. Your settings and files stay on this Mac, unless you remove them too.", app.name))
        }
    }

    @ViewBuilder private func buttons(_ state: AppState) -> some View {
        switch state {
        // Colour is for what needs you; an app you do not have can wait.
        case .notInstalled where inRow:
            Button(L("Install")) { Task { await hub.install(app) } }.explained(L("Download %@ from GitHub, check it and put it in Applications", app.name)).disabled(!online.isOnline)
        case .update where inRow:
            more
            let button = Button { Task { await hub.install(app) } } label: { wide(L("Update")) }.explained(L("Put in the new version of %@. Your settings stay, and the version you have now is kept.", app.name)).disabled(!online.isOnline)
            // With several updates "Update all" at the top has the colour: one button that stands out, not one per row.
            if hub.allowedUpdates.count > 1 { button } else { button.buttonStyle(.familyMain) }
        case .upToDate where inRow, .installed where inRow:
            more
            Button { hub.open(app) } label: { wide(L("Open")) }.explained(L("Open %@", app.name))
        case .notInstalled(let release):
            notesButton(release)
            Button(L("Install")) { Task { await hub.install(app) } }.explained(L("Download %@ from GitHub, check it and put it in Applications", app.name)).buttonStyle(.familyMain).disabled(!online.isOnline)
        case .update(_, let release):
            notesButton(release)
            Button(L("Open")) { hub.open(app) }.explained(L("Open %@", app.name))
            Button(L("Update")) { Task { await hub.install(app) } }.explained(L("Put in the new version of %@. Your settings stay, and the version you have now is kept.", app.name)).buttonStyle(.familyMain).disabled(!online.isOnline)
        case .upToDate, .installed:
            Button(L("Remove…")) { asksRemove = true }.explained(L("Move %@ to the Trash. You choose whether your settings go too.", app.name))
            Button(L("Open")) { hub.open(app) }.explained(L("Open %@", app.name)).buttonStyle(.familyMain)
        // A build of the maker: only open it or show it, nothing that changes it.
        case .workingCopy:
            Button(L("Show in Finder")) { hub.showInFinder(app) }
            Button(L("Open")) { hub.open(app) }.explained(L("Open %@", app.name)).buttonStyle(.familyMain)
        // Not out yet: there may be no page on GitHub at all, so no link that goes nowhere.
        case .comingSoon: EmptyView()
        case .notChecked:
            Button(L("Check now")) { Task { await hub.check() } }.disabled(!online.isOnline)
        case .tooOld, .unreachable, .checking:
            Button(L("On GitHub")) { NSWorkspace.shared.open(app.page) }
        }
    }

    private func wide(_ title: String) -> some View { Text(title).frame(minWidth: 62) }

    /// The less common things, in a menu so the page stays calm.
    private var more: some View {
        Menu {
            if inRow {
                if hub.state(app).isUpdate { Button(L("Open")) { hub.open(app) } }
                Button(L("Show more about %@", app.name)) { Navigation.shared.show(app) }
            }
            Button(L("Show in Finder")) { hub.showInFinder(app) }
            Button(L("On GitHub")) { NSWorkspace.shared.open(app.page) }
            Button(L("Report a problem")) { NSWorkspace.shared.open(app.newIssuePage) }
            Divider()
            Button(L("Remove…")) { asksRemove = true }
        } label: { Image(systemName: "ellipsis") }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help(L("More")).accessibilityLabel(L("More"))
    }

    private func notesButton(_ release: GitHub.Release) -> some View {
        Button(L("What's new")) { showsNotes = true }.explained(L("Read what is new in this version"))
            .popover(isPresented: $showsNotes, arrowEdge: .bottom) { ReleaseNotes(name: app.name, release: release) }
    }

    @ViewBuilder private func progress(_ activity: Activity) -> some View {
        switch activity {
        case .downloading(let part):
            UpdateBar(part: part, width: inRow ? 70 : 120)
            // The percentage already tells enough on a small card.
            if !inRow || !AppSettings.shared.values.uiLook.progress.showsPercent { Text(L("Downloading…")).font(.system(size: 12)).foregroundColor(.quiet) }
        case .installing: UpdateBar(part: nil, width: 80); Text(L("Installing…")).font(.system(size: 12)).foregroundColor(.quiet)
        case .quitting: UpdateBar(part: nil, width: 80); Text(L("Closing %@…", app.name)).font(.system(size: 12)).foregroundColor(.quiet)
        case .removing: UpdateBar(part: nil, width: 80); Text(L("Removing…")).font(.system(size: 12)).foregroundColor(.quiet)
        }
    }
}

/// What a release says about itself on GitHub.
struct ReleaseNotes: View {
    let name: String
    let release: GitHub.Release

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(name) \(release.version)").font(.system(size: 15, weight: .semibold))
            ScrollView {
                Text(Self.text(release.notes)).font(.system(size: 13)).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
            .frame(maxHeight: 320)
            if let page = release.page { Button(L("Read on GitHub")) { NSWorkspace.shared.open(page) }.buttonStyle(.link) }
        }
        .padding(16).frame(width: 380)
    }

    /// The first piece of news, for one line in a list.
    static func firstLine(_ notes: String) -> String? {
        guard !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let first = String(text(notes, short: true).characters).split(separator: "\n").first.map(String.init) ?? ""
        let plain = first.trimmingCharacters(in: CharacterSet(charactersIn: "• ").union(.whitespaces))
        return plain.isEmpty || plain == L("No notes for this version.") ? nil : plain
    }

    /// Only bold, links and so on are drawn; the marks for headings, lists and quotes become plain text. `short` is for a few
    /// lines in a list: without the headings and the quotes around the news.
    static func text(_ notes: String, short: Bool = false) -> AttributedString {
        var lines: [String] = []
        for raw in notes.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces), indent = String(raw.prefix { $0 == " " })
            let isHeading = line.hasPrefix("#") && line.drop { $0 == "#" }.hasPrefix(" "), isQuote = line.hasPrefix(">")
            if line.hasPrefix("![") || line.hasPrefix("<!--") || (short && (isHeading || isQuote || line.isEmpty)) { continue }
            if line.count >= 3, line.allSatisfy({ $0 == "-" }) { if !short { lines.append("") } }
            else if isHeading { lines.append("**" + line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "**", with: "") + "**") }
            else if isQuote { lines.append(line.drop { $0 == ">" }.trimmingCharacters(in: .whitespaces)) }
            else if line.hasPrefix("- ") || line.hasPrefix("* ") { lines.append(indent + "• " + line.dropFirst(2)) }
            else { lines.append(raw) }
        }
        let trimmed = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return AttributedString(L("No notes for this version.")) }
        return (try? AttributedString(markdown: trimmed, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(trimmed)
    }
}

/// Your own order of the apps, by dragging, and which ones you see.
struct ArrangeSheet: View {
    @ObservedObject var hub: Hub
    @ObservedObject var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let hidden = Set(settings.values.hiddenApps)
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Arrange the apps")).font(.headline)
            Note(L("Drag to change the order. Hidden apps are not on Home; installed ones still get their updates."))
            List {
                ForEach(hub.ordered) { app in
                    HStack(spacing: 10) {
                        Image(systemName: "line.3.horizontal").foregroundColor(.quiet)
                        AppIconView(app: app, installed: hub.installed[app.id], size: 26)
                        Text(app.name).foregroundColor(hidden.contains(app.id) ? .quiet : .primary)
                        Spacer()
                        Button { toggle(app.id) } label: {
                            Image(systemName: hidden.contains(app.id) ? "eye.slash" : "eye").frame(width: 22)
                        }
                        .buttonStyle(.borderless)
                        .help(hidden.contains(app.id) ? L("Show %@", app.name) : L("Hide %@", app.name))
                        .accessibilityLabel(hidden.contains(app.id) ? L("Show %@", app.name) : L("Hide %@", app.name))
                    }
                    .padding(.vertical, 2)
                }
                .onMove { from, to in
                    var ids = hub.ordered.map(\.id)
                    ids.move(fromOffsets: from, toOffset: to)
                    settings.change { $0.appOrder = ids }
                }
            }
            .frame(minHeight: 260)
            HStack {
                Button(L("Usual order")) { settings.change { $0.appOrder = []; $0.hiddenApps = [] } }
                    .disabled(settings.values.appOrder.isEmpty && settings.values.hiddenApps.isEmpty)
                Spacer()
                Button(L("Done")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20).frame(width: 420, height: 440)
    }

    private func toggle(_ id: String) {
        settings.change { values in
            if let index = values.hiddenApps.firstIndex(of: id) { values.hiddenApps.remove(at: index) } else { values.hiddenApps.append(id) }
        }
    }
}
