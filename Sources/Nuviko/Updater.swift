import AppKit
import SwiftUI

/// Looks on GitHub for a newer Nuviko, at most once a day, and installs it when you ask for it. Nothing about the
/// user or the Mac is sent.
enum Updater {
    typealias Release = GitHub.Release
    enum Result { case newer(Release), upToDate, failed }
    private static let lastCheckKey = "lastUpdateCheck"

    /// Whether it is time to look again.
    static var isDue: Bool {
        let last = UserDefaults.standard.object(forKey: lastCheckKey) as? Date ?? .distantPast
        return Bundle.main.bundleIdentifier == AppInfo.bundleID && (Date().timeIntervalSince(last) > 86_400 || Date() < last)
    }

    static func check(_ completion: @escaping (Result) -> Void) {
        Task {
            let result: Result
            do {
                let release = try await GitHub.latest(AppInfo.repository, diskImage: "\(AppInfo.name).dmg")
                UserDefaults.standard.set(Date(), forKey: lastCheckKey)
                result = release.map { GitHub.isNewer($0.version, than: AppInfo.version) ? .newer($0) : .upToDate } ?? .upToDate
            } catch {
                result = .failed
                Log.warning(.update, "Could not look for a new Nuviko", detail: Log.describe(error))
            }
            if case let .newer(release) = result { Log.info(.update, "Nuviko \(release.version) is available") }
            await MainActor.run { completion(result) }
        }
    }

    /// False when the app cannot replace itself: it runs from the disk image, or
    /// is in a folder that belongs to someone else.
    static var canInstall: Bool {
        !AppInfo.isRunningFromDownload && Bundle.main.bundlePath.hasSuffix(".app")
            && FileManager.default.isWritableFile(atPath: Bundle.main.bundleURL.deletingLastPathComponent().path)
    }

    /// Puts the new version in place of this one. The current app stays as it is
    /// until the new one has been checked completely.
    static func install(_ release: Release, progress: @escaping (Double) -> Void = { _ in }) async throws {
        Log.info(.update, "Updating Nuviko to \(release.version)")
        do {
            _ = try await Installer.install(name: AppInfo.name, bundleID: AppInfo.bundleID, release: release, replacing: Bundle.main.bundleURL,
                                            progress: progress)
        } catch {
            Log.error(.update, "Nuviko could not update itself", error: error)
            throw error
        }
    }

    /// Opens the new version as soon as this one has stopped.
    static func reopenAfterQuit(withWindow: Bool) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "while kill -0 \"$0\" 2>/dev/null; do sleep 0.2; done; if [ \"$2\" = 1 ]; then open \"$1\" --args --window; else open -g \"$1\" --args --background; fi",
                             "\(ProcessInfo.processInfo.processIdentifier)", Bundle.main.bundlePath, withWindow ? "1" : "0"]
        try? process.run()
    }
}

/// What the window and the menu show about new versions.
final class Updates: ObservableObject {
    static let shared = Updates()
    enum State: Equatable { case unknown, checking, latest, failed, available(Updater.Release), installing }

    @Published private(set) var state = State.unknown
    /// How far the download of a new Nuviko is (0...1); nil while it is not downloading.
    @Published private(set) var part: Double?
    /// This is the first start of a newer Nuviko: the window says so, with what is new.
    @Published var isJustUpdated = false
    private var timer: Timer?

    var available: Updater.Release? { if case let .available(release) = state { return release } else { return nil } }

    func start() {
        let values = AppSettings.shared.values
        isJustUpdated = Self.isUpdate(from: values.lastVersion, to: AppInfo.version, knowsNuviko: values.knowsBasics)
        if values.lastVersion != AppInfo.version { AppSettings.shared.change { $0.lastVersion = AppInfo.version } }
        checkQuietly()
        // The app often stays open for weeks.
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in self?.checkQuietly() }
        timer?.tolerance = 600
    }

    /// Versions before 0.5.0 did not write down which one they were; someone who knows Nuviko already had one of those.
    static func isUpdate(from old: String, to new: String, knowsNuviko: Bool) -> Bool { old.isEmpty ? knowsNuviko : GitHub.isNewer(new, than: old) }

    private func checkQuietly() {
        guard AppSettings.shared.values.checksForUpdates, Updater.isDue, !AppInfo.isTest, !SafeStart.isOn else { return }
        Updater.check { [weak self] in if case let .newer(release) = $0, self?.state != .installing { self?.state = .available(release) } }
    }

    private var lastAnswer: Date?

    func check() {
        guard state != .checking, state != .installing else { return }
        // Asked again within half a minute: the answer from just now still holds.
        if state == .latest || available != nil, let last = lastAnswer, Date().timeIntervalSince(last) < Hub.coolDown, Date() >= last { return }
        state = .checking
        Updater.check { [weak self] in
            if case .failed = $0 {} else { self?.lastAnswer = Date() }
            switch $0 {
            case .newer(let release): self?.state = .available(release)
            case .upToDate: self?.state = .latest
            case .failed: self?.state = .failed
            }
        }
    }

    func install(_ release: Updater.Release) {
        guard state != .installing else { return }
        guard Updater.canInstall else { openReleases(); return }
        state = .installing
        part = 0
        Task.detached(priority: .userInitiated) { [weak self] in
            var worked = true
            // Updater.install writes what went wrong in the log. The progress already arrives on the main thread.
            do { try await Updater.install(release) { value in self?.part = value < 1 ? value : nil } } catch { worked = false }
            if worked { await Self.othersAreDone() }
            await self?.installed(release, worked)
        }
    }

    /// Nuviko never stops in the middle of another app: that one is finished first.
    static func othersAreDone(_ isBusy: @escaping @MainActor () -> Bool = { !Hub.shared.activity.isEmpty }) async {
        while await isBusy() { try? await Task.sleep(nanoseconds: 200_000_000) }
    }

    /// Puts back the Nuviko from before the last update, and starts it.
    func restorePrevious() {
        guard state != .installing, Updater.canInstall else { return }
        state = .installing
        Task.detached(priority: .userInitiated) {
            do {
                _ = try Installer.restorePrevious(name: AppInfo.name, bundleID: AppInfo.bundleID, at: Bundle.main.bundleURL)
                await Self.othersAreDone()
                await MainActor.run {
                    // Back on an older Nuviko: it does not install the newer one again by itself, it only tells.
                    UserDefaults.standard.set(Date(), forKey: "lastUpdateCheck")
                    if !AppInfo.isTest { Updater.reopenAfterQuit(withWindow: NSApp.activationPolicy() == .regular) }
                    NSApp.terminate(nil)
                }
            } catch {
                Log.error(.update, "Could not put back the previous Nuviko", error: error)
                await MainActor.run {
                    Updates.shared.state = .unknown
                    Hub.shared.message = (error as? LocalizedError)?.errorDescription
                }
            }
        }
    }

    /// A test never opens the browser.
    private func openReleases() { if !AppInfo.isTest { NSWorkspace.shared.open(AppInfo.releasesPage) } }

    @MainActor private func installed(_ release: Updater.Release, _ worked: Bool) {
        part = nil
        guard worked else {
            state = .available(release)
            Hub.shared.message = L("The update did not work; you can download it yourself.")
            openReleases()
            return
        }
        if !AppInfo.isTest { Updater.reopenAfterQuit(withWindow: NSApp.activationPolicy() == .regular) }
        NSApp.terminate(nil)
    }
}

/// The version, and what can be done about it, in the settings.
struct UpdateSettings: View {
    @ObservedObject private var updates = Updates.shared
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        Row(L("Version")) {
            HStack(spacing: 8) {
                switch updates.state {
                case .unknown: EmptyView()
                case .checking: Text(L("Checking…"))
                case .latest: Label(L("You have the latest version"), systemImage: "checkmark.circle.fill")
                case .failed: Text(L("Could not check. Are you online?"))
                case .available(let release): Text(L("Version %@ is available", release.version))
                case .installing: UpdateBar(part: updates.part, width: 80); Text(updates.part != nil ? L("Downloading… %d%%", Int((updates.part ?? 0) * 100)) : L("Installing…"))
                }
                Text("\(AppInfo.version) Beta")
                OwnNotesButton()
            }
            .foregroundColor(.secondary)
        }
        if Updater.canInstall, let kept = Installer.previous(AppInfo.name, besides: AppInfo.version) {
            Row(L("Previous version: %@", kept.version)) { Button(L("Put it back")) { updates.restorePrevious() }.disabled(updates.state == .installing) }
        }
        Row(L("New versions")) {
            if let release = updates.available {
                Button(Updater.canInstall ? L("Update now") : L("Go to download")) { updates.install(release) }.buttonStyle(.borderedProminent)
            } else {
                Button(L("Check now")) { updates.check() }.disabled(updates.state == .checking || updates.state == .installing)
            }
        }
        Text(L("Nuviko then asks GitHub for the newest version of itself and of your apps. Nothing about you or your Mac is sent.")).font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// Nuviko itself on the updates page, like the other apps.
struct NuvikoUpdateRow: View {
    @ObservedObject private var updates = Updates.shared
    @ObservedObject private var hub = Hub.shared
    @ObservedObject private var online = NuvikoOnline.shared
    @Environment(\.style) private var style

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text("Nuviko").font(.system(size: 14, weight: .semibold))
                Text(line).font(.system(size: 12)).foregroundColor(.secondary)
            }
            Spacer()
            if updates.state == .installing {
                // The same bar as the other apps: how far the download is, then busy while it is put in place.
                UpdateBar(part: updates.part)
                Text(updates.part != nil ? L("Downloading… %d%%", Int((updates.part ?? 0) * 100)) : L("Installing…"))
                    .font(.system(size: 12)).foregroundColor(.secondary).monospacedDigit()
            } else if updates.state == .checking { ProgressView().controlSize(.small) }
            // "Check now" above this list also asks for Nuviko itself, so this row only gets its own button when that one
            // is not there (no apps yet: the summary then offers the App Library instead).
            if let release = updates.available {
                OwnNotesButton(release: release)
                Button(Updater.canInstall ? L("Update") : L("Go to download")) { updates.install(release) }
                    .buttonStyle(.borderedProminent).disabled(!online.isOnline)
            } else if hub.installed.isEmpty {
                Button(L("Check now")) { updates.check() }
                    .disabled(updates.state == .checking || updates.state == .installing || !online.isOnline)
            }
        }
        .controlSize(.regular)
        .padding(14)
        .background(style.shape().fill(Color(nsColor: style.box)))
        .overlay(style.shape().strokeBorder(Color(nsColor: style.border), lineWidth: 1))
    }

    private var line: String {
        let now = L("Version %@", AppInfo.version)
        switch updates.state {
        case .unknown: return now
        case .checking: return now + " · " + L("Checking…")
        case .latest: return now + " · " + L("You have the latest version")
        case .failed: return now + " · " + L("Could not check. Are you online?")
        case .available(let release): return L("Version %@ → %@", AppInfo.version, release.version)
        case .installing: return L("Installing…") + " " + L("Nuviko starts again by itself.")
        }
    }
}

/// "What's new" for Nuviko itself: a version that is ready, or the one that is running now.
struct OwnNotesButton: View {
    var release: GitHub.Release?
    @Local private var isShown = false

    var body: some View {
        Button(L("What's new")) { isShown = true }.controlSize(.small)
            .popover(isPresented: $isShown, arrowEdge: .bottom) { OwnNotes(known: release) }
    }
}

private struct OwnNotes: View {
    let known: GitHub.Release?
    @Local private var found: GitHub.Release?
    @Local private var isAsking = true
    @ObservedObject private var online = NuvikoOnline.shared

    var body: some View {
        if let release = known ?? found {
            ReleaseNotes(name: AppInfo.name, release: release)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("\(AppInfo.name) \(AppInfo.version)").font(.system(size: 15, weight: .semibold))
                if !online.isOnline {
                    OfflineNotice(.other(en: "What is new shows here once you are online again.", nl: "Wat er nieuw is zie je hier zodra je weer online bent."), dutch: Translations.language == "nl")
                } else if isAsking {
                    ProgressView().controlSize(.small)
                } else {
                    Note(L("The notes of this version could not be loaded."))
                    Button(L("Read on GitHub")) { NSWorkspace.shared.open(AppInfo.releasesPage) }.buttonStyle(.link)
                }
            }
            .padding(16).frame(width: 380, alignment: .leading)
            .task(id: online.isOnline) {
                guard online.isOnline else { return }
                isAsking = true
                let all = try? await GitHub.history(AppInfo.repository, diskImage: "\(AppInfo.name).dmg")
                guard !Task.isCancelled else { return }
                found = all?.first { $0.version == AppInfo.version }
                isAsking = false
            }
        }
    }
}
