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
        let apps = self.apps.map { (id: $0.id, bundleID: $0.bundleID) }
        let skip = Set((Array(installed.values) + Array(workingCopies.values)).map(\.path))
        Task.detached(priority: .utility) {
            let found = Self.spotlightCopies(apps: apps, skip: skip)
            await MainActor.run { if found != self.elsewhere { self.elsewhere = found } }
        }
    }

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

    func showElsewhere(_ app: CatalogApp) {
        guard let copy = elsewhere[app.id] else { return }
        NSWorkspace.shared.activateFileViewerSelecting([copy.url])
    }

    /// Puts a downloaded copy in Applications, so Nuviko can keep it up to date. Its settings stay where they are.
    @MainActor func moveToApplications(_ app: CatalogApp) {
        guard let copy = elsewhere[app.id], installed[app.id] == nil, activity[app.id] == nil else { return }
        if Installer.isRunning(app.bundleID) { message = L("Close %@ first, then try again.", app.name); return }
        let target = Installer.destination.appendingPathComponent("\(app.name).app")
        guard !FileManager.default.fileExists(atPath: target.path) else {
            message = L("There is already something called %@ in Applications.", "\(app.name).app")
            return
        }
        do {
            try FileManager.default.moveItem(at: copy.url, to: target)
            LSRegisterURL(target as CFURL, true)
            elsewhere[app.id] = nil
            message = L("%@ is now in Applications. Nuviko keeps it up to date from now on.", app.name)
            Log.info(.install, "Moved from \(copy.folder) to Applications", app: app.id)
        } catch {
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
        do {
            _ = try await NSWorkspace.shared.recycle([copy.url])
            elsewhere[app.id] = nil
            message = L("The extra %@ is in the Trash.", app.name)
            Log.info(.install, "Extra copy in \(copy.folder) moved to the Trash", app: app.id)
        } catch {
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
                Image(systemName: "doc.on.doc.fill").foregroundColor(.orange)
                Text(text(copy)).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button(L("Show")) { hub.showElsewhere(app) }.buttonStyle(.link).controlSize(.small)
                if hub.installed[app.id] == nil {
                    Button(L("Put in Applications")) { hub.moveToApplications(app) }.controlSize(.small)
                } else {
                    Button(L("Move to Trash")) { Task { await hub.trashElsewhere(app) } }.controlSize(.small)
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
