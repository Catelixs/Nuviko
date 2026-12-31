import os
import AppKit
import CoreServices
import SwiftUI

/// A copy of an app outside the Applications folders, for example one that someone downloaded from GitHub before they
/// had Nuviko. Nuviko only sees apps in Applications, so without this it would offer to install a second copy.
struct ElsewhereCopy: Equatable {
    let url: URL
    let version: String?
    /// "Downloads", "Desktop" or "Documents"
    let folder: String

    var folderName: String {
        switch folder {
        case "Downloads": return L("Downloads")
        case "Desktop": return L("Desktop")
        default: return L("Documents")
        }
    }
}

extension Hub {
    /// The folders people usually leave a download in.
    static let elsewhereFolders = ["Downloads", "Desktop", "Documents"]

    /// The folder of `path` when it is an app in one of those folders, at most one folder deep (like
    /// "~/Downloads/Curviko 1.2/Curviko.app"). Deeper is most likely a project of the maker, not a forgotten download.
    static func elsewhereFolder(of path: String, home: String) -> String? {
        guard path.hasSuffix(".app") else { return nil }
        for folder in elsewhereFolders {
            let start = home + "/" + folder + "/"
            guard path.hasPrefix(start) else { continue }
            let parts = path.dropFirst(start.count).split(separator: "/")
            guard (1...2).contains(parts.count), !parts.contains(where: { $0.hasPrefix(".") }),
                  !parts.dropLast().contains(where: { $0.hasSuffix(".app") }) else { return nil }
            return folder
        }
        return nil
    }

    /// Asks Spotlight, so Nuviko does not open those folders itself (macOS would ask the user for access).
    func lookElsewhere() {
        #if DEBUG
        if ProcessInfo.processInfo.environment["NUVIKO_APPLICATIONS"] != nil { return }
        #endif
        // One search at a time: switching to Nuviko 20 times quickly asks Spotlight once, plus once more at the end.
        let starts = Self.lookState.withLock { state -> Bool in
            if state.busy { state.again = true; return false }
            state.busy = true
            return true
        }
        guard starts else { return }
        let apps = self.apps.map { (id: $0.id, bundleID: $0.bundleID) }
        let skip = Set((Array(installed.values) + Array(workingCopies.values)).map(\.path))
        Task.detached(priority: .utility) {
            let found = Self.spotlightCopies(apps: apps, skip: skip)
            await MainActor.run {
                Self.searches += 1
                if found != self.elsewhere { self.elsewhere = found }
                let again = Self.lookState.withLock { state -> Bool in
                    state.busy = false
                    defer { state.again = false }
                    return state.again
                }
                if again { self.lookElsewhere() }
            }
        }
    }
    private static let lookState = OSAllocatedUnfairLock(initialState: (busy: false, again: false))
    /// How many Spotlight searches ran, for the tests.
    @MainActor static var searches = 0

    nonisolated private static func spotlightCopies(apps: [(id: String, bundleID: String)], skip: Set<String>) -> [String: ElsewhereCopy] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        guard let query = MDQueryCreate(kCFAllocatorDefault, "kMDItemCFBundleIdentifier == \"io.github.catelixs.*\"" as CFString, nil, nil) else { return [:] }
        MDQuerySetSearchScope(query, elsewhereFolders.map { home + "/" + $0 } as CFArray, 0)
        guard MDQueryExecute(query, CFOptionFlags(kMDQuerySynchronous.rawValue)) else { return [:] }
        var found: [String: ElsewhereCopy] = [:]
        for index in 0..<MDQueryGetResultCount(query) {
            guard let raw = MDQueryGetResultAtIndex(query, index) else { continue }
            let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
            guard let path = MDItemCopyAttribute(item, kMDItemPath) as? String, !skip.contains(path),
                  let bundleID = MDItemCopyAttribute(item, kMDItemCFBundleIdentifier) as? String,
                  let app = apps.first(where: { $0.bundleID == bundleID }),
                  let folder = elsewhereFolder(of: path, home: home) else { continue }
            let version = (MDItemCopyAttribute(item, kMDItemVersion) as? String).map { String($0.prefix(20)) }
            let copy = ElsewhereCopy(url: URL(fileURLWithPath: path), version: version, folder: folder)
            // More than one: show the newest.
            if let other = found[app.id], (other.version ?? "0").compare(version ?? "0", options: .numeric) != .orderedAscending { continue }
            found[app.id] = copy
        }
        return found
    }

    /// Spotlight can be behind, and anyone can give an app a family bundle ID: before moving or trashing, look at the
    /// copy itself. A real folder (no link), the right bundle ID in its own Info.plist, and an intact signature.
    nonisolated static func isGenuine(_ copy: URL, bundleID: String) -> Bool {
        guard let values = try? copy.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey]),
              values.isSymbolicLink != true, values.isDirectory == true,
              NSDictionary(contentsOf: copy.appendingPathComponent("Contents/Info.plist"))?["CFBundleIdentifier"] as? String == bundleID
        else { return false }
        return Installer.isIntact(copy)
    }

    func showElsewhere(_ app: CatalogApp) {
        guard let copy = elsewhere[app.id] else { return }
        NSWorkspace.shared.activateFileViewerSelecting([copy.url])
    }

    /// Puts a downloaded copy in Applications, so Nuviko can keep it up to date. Its settings stay where they are.
    @MainActor func moveToApplications(_ app: CatalogApp) async {
        guard let copy = elsewhere[app.id], installed[app.id] == nil, activity[app.id] == nil else { return }
        if Installer.isRunning(app.bundleID) { message = L("Close %@ first, then try again.", app.name); return }
        let target = Installer.destination.appendingPathComponent("\(app.name).app")
        guard !FileManager.default.fileExists(atPath: target.path) else {
            message = L("There is already something called %@ in Applications.", "\(app.name).app")
            return
        }
        // Gone from the list right away, so a second click does nothing while the copy is checked.
        elsewhere[app.id] = nil
        let genuine = await Task.detached(priority: .userInitiated) { Self.isGenuine(copy.url, bundleID: app.bundleID) }.value
        guard genuine else {
            message = L("This copy of %@ is not the real app or is damaged, so Nuviko leaves it alone. Install %@ on Home instead.", app.name, app.name)
            Log.warning(.install, "Copy in \(copy.folder) is not genuine; not moved", app: app.id)
            return
        }
        do {
            guard !FileManager.default.fileExists(atPath: target.path) else { throw CocoaError(.fileWriteFileExists) }
            try FileManager.default.moveItem(at: copy.url, to: target)
            Installer.register(target)
            message = L("%@ is now in Applications. Nuviko keeps it up to date from now on.", app.name)
            Log.info(.install, "Moved from \(copy.folder) to Applications", app: app.id)
        } catch {
            elsewhere[app.id] = copy
            message = L("%@ could not be moved. Drag it to Applications yourself.", app.name)
            Log.warning(.install, "Could not move from \(copy.folder) to Applications", app: app.id, detail: Log.describe(error))
            NSWorkspace.shared.activateFileViewerSelecting([copy.url])
        }
        scan()
    }

    /// The extra copy goes to the Trash (it can come back out); the one in Applications and the settings stay.
    @MainActor func trashElsewhere(_ app: CatalogApp) async {
        guard let copy = elsewhere[app.id], installed[app.id] != nil else { return }
        if Installer.isRunning(app.bundleID, at: copy.url) { message = L("Close %@ first, then try again.", app.name); return }
        // Gone from the list right away, so a second click does nothing; back when it did not work.
        elsewhere[app.id] = nil
        // Only what really is a copy of the app; it goes to the Trash, so it can come back out.
        guard await Task.detached(priority: .userInitiated, operation: { Self.isGenuine(copy.url, bundleID: app.bundleID) }).value else {
            message = L("This copy of %@ is not the real app or is damaged, so Nuviko leaves it alone. You can put it in the Trash yourself.", app.name)
            Log.warning(.install, "Copy in \(copy.folder) is not genuine; not trashed", app: app.id)
            scan()
            return
        }
        do {
            _ = try await NSWorkspace.shared.recycle([copy.url])
            message = L("The extra %@ is in the Trash.", app.name)
            Log.info(.install, "Extra copy in \(copy.folder) moved to the Trash", app: app.id)
        } catch {
            elsewhere[app.id] = copy
            message = L("%@ could not be moved to the Trash.", app.name)
            Log.warning(.install, "Could not trash the extra copy", app: app.id, detail: Log.describe(error))
        }
        scan()
    }
}

/// Under an app: "Curviko is in your Downloads folder", with what you can do about it.
struct ElsewhereLine: View {
    let app: CatalogApp
    @ObservedObject var hub: Hub

    var body: some View {
        if let copy = hub.elsewhere[app.id] {
            HStack(spacing: 8) {
                Image(systemName: "doc.on.doc.fill").foregroundColor(.notice)
                Text(text(copy)).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button(L("Show")) { hub.showElsewhere(app) }.explained(L("Show this copy in Finder")).buttonStyle(.link).controlSize(.small)
                if hub.installed[app.id] == nil {
                    Button(L("Put in Applications")) { Task { await hub.moveToApplications(app) } }.explained(L("Check whether this is the real %@ and move it to Applications", app.name)).controlSize(.small)
                } else {
                    Button(L("Move to Trash")) { Task { await hub.trashElsewhere(app) } }.explained(L("Only the extra copy goes to the Trash; the one in Applications stays")).controlSize(.small)
                }
            }
            .disabled(hub.activity[app.id] != nil)
            .onTapGesture {} // not the card's tap
        }
    }

    private func text(_ copy: ElsewhereCopy) -> String {
        if hub.installed[app.id] == nil {
            return L("%@ is in your %@ folder. Put it in Applications, then Nuviko keeps it up to date. Your settings stay.", app.name, copy.folderName)
        }
        if let version = copy.version { return L("There is another %@ %@ in %@. The one in Applications is enough.", app.name, version, copy.folderName) }
        return L("There is another %@ in %@. The one in Applications is enough.", app.name, copy.folderName)
    }
}
