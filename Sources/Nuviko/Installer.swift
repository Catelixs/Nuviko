import AppKit
import CryptoKit

/// Downloads a disk image from GitHub and puts the app from it on this Mac, in the same careful way as the updaters
/// inside the apps: the old copy stays as it is until the new one has been checked completely.
///
/// Files that Nuviko downloads get no quarantine mark, so macOS does not show its warning for apps installed here.
enum Installer {
    enum Problem: LocalizedError {
        case download, digest, contents, place, full, stillOpen(String), unverifiable, noPrevious, notKept, keptDamaged

        var errorDescription: String? {
            switch self {
            case .download: return L("The download did not work. Are you online?")
            case .digest: return L("The download was damaged. Try again.")
            case .contents: return L("The disk image does not contain the right app.")
            case .place: return L("Nuviko may not put apps there. Try it with the download from GitHub.")
            case .full: return L("There is not enough room on your disk. Make some space and try again.")
            case .stillOpen(let name): return L("%@ is still open. Quit it and try again.", name)
            case .unverifiable: return L("This version cannot be checked, so Nuviko does not install it. You can download it from GitHub yourself.")
            case .noPrevious: return L("There is no earlier version kept on this Mac.")
            case .notKept: return L("The version you have now could not be kept, so nothing was changed. Is your disk full?")
            case .keptDamaged: return L("The kept version is damaged, so nothing was changed. You can choose an older version in the version history.")
            }
        }
    }

    /// Where a new app goes: the Applications folder, or the one in your home folder when that may not be changed.
    static var destination: URL {
        #if DEBUG
        if let test = ProcessInfo.processInfo.environment["NUVIKO_APPLICATIONS"] { return URL(fileURLWithPath: test, isDirectory: true) }
        #endif
        let main = URL(fileURLWithPath: "/Applications", isDirectory: true)
        if FileManager.default.isWritableFile(atPath: main.path) { return main }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
    }

    /// A folder for one download. The number of this process is in the name, so `clearLeftOvers` never touches one in use.
    static func workFolder(of process: Int32 = getpid()) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("Nuviko-install-\(process)-\(UUID().uuidString)", isDirectory: true)
    }

    /// What is left when Nuviko was stopped in the middle of installing (a crash, a forced quit): the download, and its disk
    /// image that is still attached. macOS clears that only after days or a restart. Takes a moment, so never on the main thread.
    static func clearLeftOvers() {
        let files = FileManager.default
        for folder in (try? files.contentsOfDirectory(at: files.temporaryDirectory, includingPropertiesForKeys: nil)) ?? [] {
            let parts = folder.lastPathComponent.split(separator: "-", maxSplits: 3)
            guard parts.count == 4, parts[0] == "Nuviko", parts[1] == "install", UUID(uuidString: String(parts[3])) != nil,
                  let process = Int32(parts[2]), process > 0, process != getpid(),
                  kill(process, 0) != 0, errno == ESRCH,
                  (try? files.attributesOfItem(atPath: folder.path))?[.type] as? FileAttributeType == .typeDirectory else { continue }
            let disk = folder.appendingPathComponent("disk", isDirectory: true)
            if isMounted(disk) { try? run("/usr/bin/hdiutil", ["detach", disk.path, "-force", "-quiet"]) }
            // Still attached: then it stays for the next time.
            guard !isMounted(disk) else { continue }
            try? files.removeItem(at: folder)
            Log.info(.install, "Cleared what was left of an install that was stopped halfway")
        }
    }

    /// How much fits on the disk of this folder, with what macOS clears by itself when it is needed. Unknown: no limit.
    static func freeSpace(at folder: URL) -> Int64 {
        let values = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
        guard let now = values?.volumeAvailableCapacity else { return .max }
        return max(Int64(now), values?.volumeAvailableCapacityForImportantUsage ?? 0)
    }

    /// All files in an app together.
    static func contentSize(of app: URL) -> Int64 {
        let all = FileManager.default.enumerator(at: app, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey])
        return (all?.compactMap { $0 as? URL } ?? []).reduce(0) { sum, file in
            let values = try? file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            return sum + (values?.isRegularFile == true ? Int64(values?.fileSize ?? 0) : 0)
        }
    }

    /// Another disk begins at this folder.
    static func isMounted(_ folder: URL) -> Bool {
        var here = stat(), above = stat()
        return lstat(folder.path, &here) == 0 && lstat(folder.deletingLastPathComponent().path, &above) == 0 && here.st_dev != above.st_dev
    }

    /// Puts `release` in place of `existing`, or in `destination`. Gives where the app is now.
    static func install(name: String, bundleID: String, release: GitHub.Release, replacing existing: URL?,
                        progress: @escaping (Double) -> Void = { _ in }) async throws -> URL {
        let files = FileManager.default
        let work = workFolder()
        try files.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: work) }

        // Without the fingerprint of GitHub there is nothing to check the download against.
        guard !release.digest.isEmpty else { throw Problem.unverifiable }
        let image = work.appendingPathComponent("\(name).dmg")
        guard freeSpace(at: work) > Int64(release.size) else { throw Problem.full }
        try await download(release.download, to: image, limit: maxBytes(release.size), progress: progress)
        let hash = SHA256.hash(data: try Data(contentsOf: image, options: .mappedIfSafe)).map { String(format: "%02x", $0) }.joined()
        guard hash == release.digest.lowercased() else { throw Problem.digest }
        return try place(image: image, name: name, bundleID: bundleID, version: release.version, replacing: existing, work: work)
    }

    /// The part after downloading; also used by the tests with a disk image of their own.
    static func place(image: URL, name: String, bundleID: String, version: String?, replacing existing: URL?, work: URL) throws -> URL {
        let files = FileManager.default
        let disk = work.appendingPathComponent("disk", isDirectory: true)
        try run("/usr/bin/hdiutil", ["attach", image.path, "-nobrowse", "-readonly", "-noautoopen", "-quiet", "-mountpoint", disk.path])
        defer { try? run("/usr/bin/hdiutil", ["detach", disk.path, "-force", "-quiet"]) }

        // Usually "<name>.app", but any app with the right bundle ID will do.
        let candidates = (try? files.contentsOfDirectory(at: disk, includingPropertiesForKeys: [.isSymbolicLinkKey])) ?? []
        guard let source = ([disk.appendingPathComponent("\(name).app")] + candidates.filter { $0.pathExtension == "app" })
            .first(where: { identifier(of: $0) == bundleID && (try? $0.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true }) else { throw Problem.contents }

        let target = existing ?? destination.appendingPathComponent("\(name).app")
        try? files.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        // On the same disk as where it goes, so putting it in place is one step.
        let near = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: target.deletingLastPathComponent(), create: true)
        defer { try? files.removeItem(at: near) }
        let new = near.appendingPathComponent("\(name).app")
        // Looked at before copying, so the disk is never filled to the last byte.
        let size = contentSize(of: source)
        guard freeSpace(at: near) > size else { throw Problem.full }
        do { try run("/usr/bin/ditto", [source.path, new.path]) } catch { throw contentSize(of: new) < size ? Problem.full : error }
        guard (try? run("/usr/bin/codesign", ["--verify", "--deep", "--strict", new.path])) != nil, identifier(of: new) == bundleID else {
            // Something else filled the disk meanwhile, such as another app that is being installed: ditto does not always say so.
            throw contentSize(of: new) < size ? Problem.full : Problem.contents
        }
        if let version, let found = self.version(of: new), found != version { Log.warning(.install, "\(name) says it is \(found), the release \(version)") }

        // The version that is there now stays on this Mac, so it can come back with one click.
        // Never in the way of an update: when keeping does not work, the update still goes on.
        // The same version once more says nothing new, and would push out the older one that is kept.
        let isSame = self.version(of: target) != nil && self.version(of: target) == self.version(of: new)
        let kept = files.fileExists(atPath: target.path) && !isSame ? try? keep(target, name: name) : nil
        do {
            if files.fileExists(atPath: target.path) { _ = try files.replaceItemAt(target, withItemAt: new) } else { try files.moveItem(at: new, to: target) }
        } catch {
            // The version kept before stays the kept one.
            if let kept, kept.isNew { try? files.removeItem(at: kept.zip) }
            throw Problem.place
        }
        if let kept { keepOnly(kept.zip, name: name) }
        // Launch Services should know the new version right away.
        register(target)
        return target
    }

    // MARK: - The previous version

    /// One earlier version of each app, as "<name> <version>.zip". A zip and not an app, so macOS never opens the old
    /// one by mistake.
    static var previousVersions: URL { AppInfo.support.appendingPathComponent("Previous versions", isDirectory: true) }

    /// The kept version of an app, if there is one. When Nuviko was stopped halfway there can be two for a while: then the
    /// newest file that is not `now`, the version that is in use. Only `now` itself kept: there is nothing to go back to.
    static func previous(_ name: String, besides now: String?) -> (file: URL, version: String)? {
        func age(_ file: URL) -> Date { (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date ?? .distantPast }
        let all = allPrevious(name).sorted { age($0.file) > age($1.file) }
        return all.first { $0.version != now.map(plain) }
    }

    /// A version as it is in a file name: only letters, digits, dots and dashes.
    private static func plain(_ version: String) -> String {
        let cleaned = String(version.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || ".-_".unicodeScalars.contains($0) }.map(Character.init).prefix(30))
            .replacingOccurrences(of: "..", with: ".")
        return cleaned.isEmpty ? "unknown" : cleaned
    }

    private static func allPrevious(_ name: String) -> [(file: URL, version: String)] {
        let files = (try? FileManager.default.contentsOfDirectory(at: previousVersions, includingPropertiesForKeys: nil)) ?? []
        // "<name> <version>.zip", and the version never has a space: "Curviko Pro 3.0.zip" is not a version of Curviko.
        func version(_ file: URL) -> String? {
            let base = file.deletingPathExtension().lastPathComponent
            guard file.pathExtension == "zip", base.hasPrefix(name + " ") else { return nil }
            let rest = String(base.dropFirst(name.count + 1))
            return rest.isEmpty || rest.contains(" ") ? nil : rest
        }
        return files.compactMap { file in version(file).map { (file, $0) } }
    }

    /// At the start: what is left when Nuviko was stopped halfway. A kept version that was put aside gets its name back.
    static func tidy() {
        let files = FileManager.default
        for file in (try? files.contentsOfDirectory(at: previousVersions, includingPropertiesForKeys: nil)) ?? [] {
            if file.pathExtension == "part" { try? files.removeItem(at: file) }
            if file.pathExtension == "restoring" { try? files.moveItem(at: file, to: file.deletingPathExtension()) }
        }
    }

    /// Keeps the app as it is now, before anything replaces it: from then on it can come back, also when Nuviko stops halfway.
    /// The one that was kept before stays until `keepOnly`. `isNew` is false when this version was already kept.
    private static func keep(_ app: URL, name: String) throws -> (zip: URL, isNew: Bool) {
        let files = FileManager.default
        let zip = previousVersions.appendingPathComponent("\(name) \(plain(self.version(of: app) ?? "?")).zip"), part = zip.appendingPathExtension("part")
        do {
            try files.createDirectory(at: previousVersions, withIntermediateDirectories: true)
            try? files.removeItem(at: part)
            try run("/usr/bin/ditto", ["-c", "-k", "--keepParent", app.path, part.path])
            let isNew = !files.fileExists(atPath: zip.path)
            if isNew { try files.moveItem(at: part, to: zip) } else { _ = try files.replaceItemAt(zip, withItemAt: part) }
            // The replaced file keeps its old capitals ("2.0b" for "2.0B"): the name has to say what is in it.
            if let same = allPrevious(name).first(where: { $0.file.lastPathComponent.caseInsensitiveCompare(zip.lastPathComponent) == .orderedSame }),
               same.file.lastPathComponent != zip.lastPathComponent { try? files.moveItem(at: same.file, to: zip) }
            return (zip, isNew)
        } catch {
            try? files.removeItem(at: part)
            Log.warning(.install, "Could not keep the previous version of \(name)", detail: Log.describe(error))
            throw error
        }
    }

    /// Only one per app: the older ones go once the new app is in its place. "2.0b" and "2.0B" are the same file on a Mac.
    private static func keepOnly(_ zip: URL, name: String) {
        for old in allPrevious(name) where old.file.lastPathComponent.caseInsensitiveCompare(zip.lastPathComponent) != .orderedSame { try? FileManager.default.removeItem(at: old.file) }
        Log.info(.install, "Kept \(zip.deletingPathExtension().lastPathComponent) as the previous version")
    }

    /// Puts the kept version back in place of `current`, after the same checks as a download. The version that was
    /// there becomes the kept one, so you can also go forward again.
    static func restorePrevious(name: String, bundleID: String, at current: URL) throws -> URL {
        guard let kept = previous(name, besides: version(of: current)) else { throw Problem.noPrevious }
        let files = FileManager.default
        let near = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: current.deletingLastPathComponent(), create: true)
        defer { try? files.removeItem(at: near) }
        guard (try? run("/usr/bin/ditto", ["-x", "-k", kept.file.path, near.path])) != nil,
              let app = (try? files.contentsOfDirectory(at: near, includingPropertiesForKeys: nil))?.first(where: { $0.pathExtension == "app" && identifier(of: $0) == bundleID }),
              (try? run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path])) != nil else { throw Problem.keptDamaged }
        // Without a copy of the version that is here now there is no way forward again: then nothing changes.
        guard let now = try? keep(current, name: name) else { throw Problem.notKept }
        do {
            _ = try files.replaceItemAt(current, withItemAt: app)
        } catch {
            if now.isNew { try? files.removeItem(at: now.zip) }
            throw Problem.place
        }
        // The kept version that is back in use goes only now.
        keepOnly(now.zip, name: name)
        register(current)
        Log.info(.install, "\(name) \(kept.version) is back")
        return current
    }

    /// The signature still fits everything in the app. An icon of your own (Finder or Ikooniko) leaves a mark on the app that
    /// the strict check refuses; then a copy without such marks tells whether the app itself is untouched.
    static func isIntact(_ app: URL) -> Bool {
        func check(_ place: URL) -> Bool { (try? run("/usr/bin/codesign", ["--verify", "--deep", "--strict", place.path])) != nil }
        if check(app) { return true }
        guard (try? app.resourceValues(forKeys: [.customIconKey]))?.customIcon != nil || FileManager.default.fileExists(atPath: app.appendingPathComponent("Icon\r").path) else { return false }
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("Nuviko-check-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let copy = work.appendingPathComponent(app.lastPathComponent)
        guard (try? FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)) != nil,
              (try? run("/usr/bin/ditto", ["--noextattr", "--norsrc", app.path, copy.path])) != nil else { return false }
        return check(copy)
    }

    /// Launch Services should know an app that just changed. Not the ones of a test: those would stay in its list for good.
    static func register(_ app: URL) {
        #if DEBUG
        if ProcessInfo.processInfo.environment["NUVIKO_APPLICATIONS"] != nil { return }
        #endif
        LSRegisterURL(app as CFURL, true)
    }

    static func identifier(of app: URL) -> String? { Bundle(url: app)?.bundleIdentifier ?? info(app)?["CFBundleIdentifier"] as? String }
    static func version(of app: URL) -> String? { info(app)?["CFBundleShortVersionString"] as? String }
    private static func info(_ app: URL) -> NSDictionary? { NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")) }

    // MARK: - Downloading

    final class Watcher: NSObject, @unchecked Sendable {
        var observation: NSKeyValueObservation?
        /// The last whole percent that was told.
        private var told = -1

        func isNew(_ part: Double) -> Bool {
            let percent = part < 1 ? Int(part * 100) : 100
            defer { told = percent }
            return percent != told
        }
    }

    /// Not much more than GitHub said it is; without a size, never more than 2 GB. So nothing can fill the disk before the check.
    static func maxBytes(_ size: Int) -> Int64 { size > 0 ? Int64(size) + Int64(size) / 10 + 1_000_000 : 2_000_000_000 }

    private static func download(_ url: URL, to file: URL, limit: Int64, progress: @escaping (Double) -> Void) async throws {
        let watcher = Watcher()
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            let task = URLSession.shared.downloadTask(with: url) { location, response, error in
                watcher.observation = nil
                let status = (response as? HTTPURLResponse)?.statusCode
                guard let location, status == 200 else {
                    Log.warning(.install, "Download failed: \(url.lastPathComponent)", detail: error.map(Log.describe) ?? "HTTP \(status.map(String.init) ?? "?")")
                    let noRoom = [NSURLErrorCannotCreateFile, NSURLErrorCannotWriteToFile].contains((error as? URLError)?.errorCode)
                    return done.resume(throwing: noRoom ? Problem.full : Problem.download)
                }
                do { try FileManager.default.moveItem(at: location, to: file); done.resume() } catch { done.resume(throwing: Problem.download) }
            }
            watcher.observation = task.progress.observe(\.fractionCompleted) { [weak task] value, _ in
                if let task, task.countOfBytesReceived > limit || task.countOfBytesExpectedToReceive > limit {
                    Log.warning(.install, "Download stopped: bigger than GitHub said (\(url.lastPathComponent))")
                    task.cancel()
                    return
                }
                let part = value.fractionCompleted
                // A fast download reports hundreds of small steps a second, and every step draws the page again.
                guard watcher.isNew(part) else { return }
                DispatchQueue.main.async { progress(part) }
            }
            task.resume()
        }
    }

    // MARK: - Running apps

    /// The copies of the app that are open. With `app`: only the copy at that place, so a second copy elsewhere
    /// (such as a maker's own build) is left alone.
    static func running(_ bundleID: String, at app: URL? = nil) -> [NSRunningApplication] {
        let all = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        guard let app else { return all }
        let path = app.resolvingSymlinksInPath().standardizedFileURL.path
        return all.filter { $0.bundleURL?.resolvingSymlinksInPath().standardizedFileURL.path == path }
    }

    /// Asks the app to quit, and waits until it did. False when it is still open.
    static func quit(_ bundleID: String, at app: URL? = nil) async -> Bool {
        let open = running(bundleID, at: app)
        guard !open.isEmpty else { return true }
        open.forEach { $0.terminate() }
        for _ in 0..<60 {
            try? await Task.sleep(nanoseconds: 250_000_000)
            if open.allSatisfy(\.isTerminated) { return true }
        }
        return false
    }

    static func isRunning(_ bundleID: String, at app: URL? = nil) -> Bool { !running(bundleID, at: app).isEmpty }

    /// Opens it again after an update, without a window: the apps of the family understand `--background`.
    static func reopen(_ app: URL, inBackground: Bool) {
        #if DEBUG
        if ProcessInfo.processInfo.environment["NUVIKO_NO_OPEN"] != nil {
            Log.info(.app, "Would open \(app.lastPathComponent)")
            return
        }
        #endif
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = !inBackground
        if inBackground { configuration.arguments = ["--background"] }
        NSWorkspace.shared.openApplication(at: app, configuration: configuration)
    }

    static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            Log.warning(.install, "\((tool as NSString).lastPathComponent) \(arguments.first ?? "") stopped with \(process.terminationStatus)")
            throw Problem.place
        }
    }
}
