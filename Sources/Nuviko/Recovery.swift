import AppKit
import CommonCrypto
import CryptoKit

/// A recovery file for Nuviko: on a new Mac, or after a reinstall, the maker goes on where they were.
/// Locked with a password of their own (PBKDF2 + AES-GCM); without it the file is only noise.
///
/// In it: the settings, the update history, the counted downloads and visitors, the connected apps, the developer key and the
/// GitHub token. Not in it: the log, caches, previous versions, the unlock code of this Mac (that only fits this Mac).
enum Recovery {
    static let fileExtension = "nuvikoherstel"
    static let files = ["settings.json", "history.json", "downloads.json", "visitors.json", "own-downloads.json", "going-back.json", "links.json"]
    private static let rounds = 300_000

    enum Problem: Error { case wrongPassword, notARecoveryFile, newerVersion }

    struct Contents: Codable, Equatable {
        var version = 1
        var made = Date()
        var from: String = AppInfo.build
        var files: [String: Data] = [:]
        var devKey: String?
        var token: String?
    }

    private struct Sealed: Codable {
        var format = "nuviko-recovery"
        var version = 1
        var rounds: Int
        var salt: Data
        var box: Data
    }

    // MARK: - Locking, without anything of this Mac, so the tests can use them

    static func seal(_ contents: Contents, password: String, rounds: Int = Recovery.rounds) throws -> Data {
        let salt = Data((0..<16).map { _ in UInt8.random(in: 0...255) })
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let box = try AES.GCM.seal(try encoder.encode(contents), using: key(password, salt: salt, rounds: rounds)).combined!
        let output = JSONEncoder()
        output.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try output.encode(Sealed(rounds: rounds, salt: salt, box: box))
    }

    static func open(_ data: Data, password: String) throws -> Contents {
        guard let sealed = try? JSONDecoder().decode(Sealed.self, from: data), sealed.format == "nuviko-recovery",
              (1...5_000_000).contains(sealed.rounds), sealed.salt.count >= 8 else { throw Problem.notARecoveryFile }
        guard sealed.version <= 1 else { throw Problem.newerVersion }
        let plain: Data
        do { plain = try AES.GCM.open(AES.GCM.SealedBox(combined: sealed.box), using: key(password, salt: sealed.salt, rounds: sealed.rounds)) } catch { throw Problem.wrongPassword }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let contents = try? decoder.decode(Contents.self, from: plain) else { throw Problem.notARecoveryFile }
        guard contents.version <= 1 else { throw Problem.newerVersion }
        return contents
    }

    private static func key(_ password: String, salt: Data, rounds: Int) -> SymmetricKey {
        let password = Array(password.utf8)
        var out = [UInt8](repeating: 0, count: 32)
        salt.withUnsafeBytes { salt in
            _ = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password.map { CChar(bitPattern: $0) }, password.count,
                                     salt.bindMemory(to: UInt8.self).baseAddress, salt.count,
                                     CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(rounds), &out, out.count)
        }
        return SymmetricKey(data: out)
    }

    // MARK: - This Mac

    /// What goes in the file now.
    static func collect() -> Contents {
        var contents = Contents()
        for name in files { contents.files[name] = try? Data(contentsOf: AppInfo.support.appendingPathComponent(name)) }
        contents.devKey = (try? String(contentsOf: DevAccess.keyFile, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        contents.token = GitHubToken.value
        return contents
    }

    /// Files wait here until Nuviko starts again, so nothing that runs now writes over them.
    static var staging: URL { AppInfo.support.appendingPathComponent("Restore") }
    private static var part: URL { AppInfo.support.appendingPathComponent("Restore.part") }

    /// Puts it back: the key and the token at once, the files at the next start. Everything or nothing: when a step does
    /// not work (a full disk), the key that is here stays and no half restore waits for the next start.
    static func restore(_ contents: Contents) throws {
        let files = FileManager.default
        // Complete first, next to the place where the next start looks.
        try? files.removeItem(at: part)
        do {
            try files.createDirectory(at: part, withIntermediateDirectories: true)
            for (name, data) in contents.files where Self.files.contains(name) {
                try data.write(to: part.appendingPathComponent(name), options: .atomic)
            }
            if files.fileExists(atPath: staging.path) { try files.removeItem(at: staging) }
            try files.moveItem(at: part, to: staging)
            if let key = contents.devKey { try restoreKey(key) }
        } catch {
            try? files.removeItem(at: part)
            try? files.removeItem(at: staging)
            throw error
        }
        if let token = contents.token, !token.isEmpty, !GitHubToken.save(token) { Log.warning(.app, "The token of the recovery file could not be kept") }
        Log.info(.app, "Recovery file restored: \(contents.files.count) files\(contents.devKey == nil ? "" : ", developer key")\(contents.token == nil ? "" : ", token")")
    }

    /// Never loses a key: the one that was here is copied next to it first, and without that copy nothing changes.
    private static func restoreKey(_ key: String) throws {
        guard Data(base64Encoded: key).flatMap({ try? Curve25519.Signing.PrivateKey(rawRepresentation: $0) }) != nil else { return }
        let files = FileManager.default, place = DevAccess.keyFile, folder = place.deletingLastPathComponent()
        if files.fileExists(atPath: place.path) {
            if (try? String(contentsOf: place, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) == key { return }
            let name = "Nuviko dev key (before \(stamp))"
            var old = folder.appendingPathComponent(name), number = 2
            while files.fileExists(atPath: old.path) { old = folder.appendingPathComponent("\(name) \(number)"); number += 1 }
            try files.copyItem(at: place, to: old)
        }
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(key.utf8).write(to: place, options: .atomic)
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: place.path)
    }

    /// Set at the start when a recovery file was just put back.
    private(set) static var justRestored = false
    /// Set at the start when a part of a recovery file could not be put back; it is still there for the next start.
    private(set) static var isIncomplete = false

    /// At the start, before anything reads its file: a restored recovery file, and once the data of the old Nuviko.
    static func prepare() {
        // A restore that was stopped halfway never counts.
        try? FileManager.default.removeItem(at: part)
        moveFoldersAside(in: AppInfo.support)
        applyStaged()
        adoptDevFolder()
    }

    /// A folder with the name of one of Nuviko's files would block every save of it, without a word: it goes aside.
    static func moveFoldersAside(in home: URL) {
        for name in files + ["log.json", "catalog.json", "github-cache.json", "waiting-styles.json", "access.json"] {
            var isFolder: ObjCBool = false
            let file = home.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: file.path, isDirectory: &isFolder), isFolder.boolValue { AppSettings.keepBroken(file) }
        }
    }

    /// There used to be a separate Nuviko with its own folder. What only it had comes along, once; nothing is overwritten.
    static func adoptDevFolder() {
        let files = FileManager.default
        let old = AppInfo.support.deletingLastPathComponent().appendingPathComponent("Nuviko", isDirectory: true)
        guard old != AppInfo.support, files.fileExists(atPath: old.path), !files.fileExists(atPath: AppInfo.support.appendingPathComponent(".adopted").path) else { return }
        try? files.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
        for name in ["downloads.json", "links.json"] where !files.fileExists(atPath: AppInfo.support.appendingPathComponent(name).path) {
            try? files.copyItem(at: old.appendingPathComponent(name), to: AppInfo.support.appendingPathComponent(name))
        }
        files.createFile(atPath: AppInfo.support.appendingPathComponent(".adopted").path, contents: nil)
    }

    /// At the start, before anything reads its file. What does not work now stays waiting for the next start.
    static func applyStaged() {
        let files = FileManager.default
        (justRestored, isIncomplete) = (false, false)
        guard let names = try? files.contentsOfDirectory(atPath: staging.path), !names.isEmpty else { return }
        for name in names where Self.files.contains(name) {
            let target = AppInfo.support.appendingPathComponent(name), new = staging.appendingPathComponent(name)
            do {
                if files.fileExists(atPath: target.path) { _ = try files.replaceItemAt(target, withItemAt: new) } else { try files.moveItem(at: new, to: target) }
                // The old backup would otherwise win over the restored settings if they cannot be read.
                if name == "settings.json" { try? files.removeItem(at: AppInfo.support.appendingPathComponent("settings.backup.json")) }
            } catch {
                isIncomplete = true
                Log.error(.app, "Could not put \(name) of the recovery file in place", error: error)
            }
        }
        if !isIncomplete {
            justRestored = true
            try? files.removeItem(at: staging)
        }
    }

    private static var stamp: String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd HH.mm"
        return format.string(from: Date())
    }

    // MARK: - Panels

    @MainActor static func export(password: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Nuviko \(stamp).\(fileExtension)"
        panel.message = L("Keep it somewhere safe, away from this Mac: a USB stick or your cloud.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        // Settings wait a moment before they are written; the file gets the newest ones.
        AppSettings.shared.saveNow()
        do {
            try seal(collect(), password: password).write(to: url, options: .atomic)
            Log.info(.app, "Recovery file made")
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            Hub.shared.message = L("The recovery file could not be made.")
            Log.error(.app, "Could not make the recovery file", error: error)
        }
    }

    @MainActor static func pick() -> Data? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = L("Choose a recovery file of Nuviko.")
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        // A real one is a few hundred kilobytes; never read something huge.
        guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size < 50_000_000 else { return Data() }
        return try? Data(contentsOf: url)
    }
}
