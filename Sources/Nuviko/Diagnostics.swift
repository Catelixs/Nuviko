import AppKit
import UniformTypeIdentifiers

/// Technical facts for Developer Mode. Only reads; nothing on the Mac changes.
enum Diagnostics {
    struct Fact: Identifiable {
        let label: String
        let value: String
        var id: String { label }
    }

    // MARK: - This Mac and Nuviko

    static func system() -> [Fact] {
        let info = ProcessInfo.processInfo
        let v = info.operatingSystemVersion
        return [
            Fact(label: "macOS", value: "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion) (\(sysctl("kern.osversion") ?? "?"))"),
            Fact(label: L("Model"), value: sysctl("hw.model") ?? "?"),
            Fact(label: L("Processor"), value: sysctl("machdep.cpu.brand_string") ?? "?"),
            Fact(label: L("Architecture"), value: architecture + (isTranslated ? " (Rosetta)" : "")),
            Fact(label: L("Cores"), value: "\(info.activeProcessorCount)"),
            Fact(label: L("Memory"), value: bytes(Int64(info.physicalMemory))),
            Fact(label: L("Free space"), value: freeSpace.map(bytes) ?? "?"),
            Fact(label: L("Thermal state"), value: ["nominal", "fair", "serious", "critical"][min(info.thermalState.rawValue, 3)]),
            Fact(label: L("Low Power Mode"), value: info.isLowPowerModeEnabled ? L("On") : L("Off"))
        ]
    }

    static func nuviko() -> [Fact] {
        let info = ProcessInfo.processInfo
        return [
            Fact(label: L("Version"), value: "\(AppInfo.version) (\(AppInfo.build))"),
            Fact(label: L("Build"), value: AppInfo.isDeveloper ? "Release, developer access" : "Release"),
            Fact(label: "Bundle ID", value: Bundle.main.bundleIdentifier ?? "?"),
            Fact(label: L("Location"), value: Log.mask(Bundle.main.bundlePath) + (AppInfo.isRunningFromDownload ? " (" + L("not moved to Applications") + ")" : "")),
            Fact(label: L("Process"), value: "PID \(info.processIdentifier)"),
            Fact(label: L("Memory in use"), value: residentMemory.map(bytes) ?? "?"),
            Fact(label: L("Started"), value: started.map { Log.stamp.string(from: $0) } ?? "?"),
            Fact(label: L("Settings and cache"), value: Log.mask(AppInfo.support.path))
        ]
    }

    private static func sysctl(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }

    static var architecture: String {
        #if arch(arm64)
        return "arm64"
        #else
        return "x86_64"
        #endif
    }

    private static var isTranslated: Bool {
        var value: Int32 = 0, size = MemoryLayout<Int32>.size
        return sysctlbyname("sysctl.proc_translated", &value, &size, nil, 0) == 0 && value == 1
    }

    /// The architecture of the processor itself, also when Nuviko runs under Rosetta.
    static var machineArchitecture: String { isTranslated ? "arm64" : architecture }

    private static var freeSpace: Int64? {
        (try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage
    }

    private static var residentMemory: Int64? {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Int64(info.resident_size) : nil
    }

    private static var started: Date? { NSRunningApplication.current.launchDate ?? AppInfo.started }

    static func bytes(_ count: Int64) -> String {
        let format = ByteCountFormatter()
        format.countStyle = .file
        // "0 KB" instead of "Zero KB", which is only English.
        format.allowsNonnumericFormatting = false
        return format.string(fromByteCount: count)
    }

    // MARK: - An installed app

    struct AppFacts {
        let version: String?
        let build: String?
        let minimumSystem: String?
        let architectures: [String]
        let size: Int64
        let signature: String
        let isQuarantined: Bool
        let isRunning: Bool
        let pids: [Int32]
        let crashReports: [URL]
        let hasSettings: Bool
        let entitlements: [String]
    }

    /// Slow: reads the whole app and asks codesign. Call it away from the main thread.
    static func facts(_ app: CatalogApp, at url: URL) -> AppFacts {
        let info = NSDictionary(contentsOf: url.appendingPathComponent("Contents/Info.plist"))
        let executable = (info?["CFBundleExecutable"] as? String).map { url.appendingPathComponent("Contents/MacOS/\($0)") }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID)
        return AppFacts(
            version: info?["CFBundleShortVersionString"] as? String,
            build: info?["CFBundleVersion"] as? String,
            minimumSystem: info?["LSMinimumSystemVersion"] as? String,
            architectures: executable.flatMap { output("/usr/bin/lipo", ["-archs", $0.path]) }?.split(separator: " ").map(String.init) ?? [],
            size: folderSize(url),
            signature: signature(url),
            isQuarantined: (try? url.resourceValues(forKeys: [.quarantinePropertiesKey]))?.quarantineProperties != nil,
            isRunning: !running.isEmpty,
            pids: running.map(\.processIdentifier),
            crashReports: crashReports(app.name),
            hasSettings: FileManager.default.fileExists(atPath: app.support.path),
            entitlements: entitlements(url)
        )
    }

    static func folderSize(_ url: URL) -> Int64 {
        guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .isRegularFileKey]) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in walker {
            total += Int64((try? file.resourceValues(forKeys: [.totalFileAllocatedSizeKey]))?.totalFileAllocatedSize ?? 0)
        }
        return total
    }

    /// "Developer ID (TEAM)", "Ad hoc" or what went wrong.
    private static func signature(_ url: URL) -> String {
        guard let text = output("/usr/bin/codesign", ["-dv", "--verbose=2", url.path], errors: true) else { return L("Not signed") }
        if text.contains("Signature=adhoc") { return L("Ad hoc") }
        let authority = text.split(separator: "\n").first { $0.hasPrefix("Authority=") }.map { String($0.dropFirst(10)) }
        let team = text.split(separator: "\n").first { $0.hasPrefix("TeamIdentifier=") }.map { String($0.dropFirst(15)) }.flatMap { $0 == "not set" ? nil : $0 }
        return [authority, team.map { "(\($0))" }].compactMap { $0 }.joined(separator: " ").nonEmpty ?? L("Signed")
    }

    private static func entitlements(_ url: URL) -> [String] {
        guard let text = output("/usr/bin/codesign", ["-d", "--entitlements", "-", "--xml", url.path]),
              let start = text.range(of: "<?xml"), let data = String(text[start.lowerBound...]).data(using: .utf8),
              let list = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return [] }
        return list.keys.sorted()
    }

    private static func crashReports(_ name: String) -> [URL] {
        let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports")
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files.filter { $0.lastPathComponent.hasPrefix(name + "-") || $0.lastPathComponent.hasPrefix(name + "_") }
            .sorted { ($0.modificationDate ?? .distantPast) > ($1.modificationDate ?? .distantPast) }
    }

    /// What a tool printed, or nil when it failed.
    static func output(_ tool: String, _ arguments: [String], errors: Bool = false) -> String? {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = errors ? FileHandle.nullDevice : pipe
        process.standardError = errors ? pipe : FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Checking an installation

    struct Check: Identifiable {
        let title: String
        let passed: Bool
        let detail: String
        var id: String { title }
    }

    /// The same demands Nuviko makes when it installs, plus a few about this Mac.
    static func validate(_ app: CatalogApp, at url: URL, release: GitHub.Release?) -> [Check] {
        let facts = facts(app, at: url)
        let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path
        let inApplications = url.path.hasPrefix("/Applications/") || url.path.hasPrefix(home + "/")
        let signed = Installer.isIntact(url)
        let runs = facts.architectures.contains(machineArchitecture)
        var checks = [
            Check(title: L("In an Applications folder"), passed: inApplications, detail: Log.mask(url.path)),
            Check(title: L("Right bundle ID"), passed: Installer.identifier(of: url) == app.bundleID, detail: Installer.identifier(of: url) ?? "?"),
            Check(title: L("Signature is intact"), passed: signed, detail: facts.signature),
            Check(title: L("Runs on this processor"), passed: runs, detail: facts.architectures.joined(separator: ", ")),
            Check(title: L("Fits this macOS"), passed: app.runsOnThisMac, detail: L("Needs macOS %@ or newer", facts.minimumSystem ?? app.minimumSystem)),
            Check(title: L("No quarantine mark"), passed: !facts.isQuarantined, detail: facts.isQuarantined ? L("macOS will warn the first time it opens") : L("Opens without a warning"))
        ]
        if let release, let version = facts.version {
            checks.append(Check(title: L("Newest version"), passed: !GitHub.isNewer(release.version, than: version), detail: "\(version) / GitHub \(release.version)"))
        }
        return checks
    }

    // MARK: - Report

    /// Everything a maker needs to look into a problem, as text. Paths in the home folder are written with "~".
    @MainActor static func report(only app: CatalogApp? = nil) async -> String {
        let hub = Hub.shared
        let apps = app.map { [$0] } ?? hub.apps
        let installed = hub.installed, releases = hub.releases
        let entries = Log.shared.entries.filter { app == nil || $0.app == app?.id || $0.app == nil }.suffix(500)
        let appLines: [String] = await Task.detached {
            apps.map { app -> String in
                var lines = ["## \(app.name)", "Bundle ID: \(app.bundleID)", "Repository: \(app.repository)", "GitHub: \(releases[app.id]?.version ?? "-")"]
                if let url = installed[app.id] {
                    let facts = facts(app, at: url)
                    lines += ["Installed: \(facts.version ?? "?") (\(facts.build ?? "?"))", "Location: \(Log.mask(url.path))",
                              "Signature: \(facts.signature)", "Architectures: \(facts.architectures.joined(separator: ", "))",
                              "Size: \(bytes(facts.size))", "Running: \(facts.isRunning ? "yes, PID " + facts.pids.map(String.init).joined(separator: ", ") : "no")",
                              "Quarantine: \(facts.isQuarantined ? "yes" : "no")", "Crash reports: \(facts.crashReports.count)"]
                    lines += validate(app, at: url, release: releases[app.id]).map { "Check \($0.passed ? "OK  " : "FAIL") \($0.title): \(Log.mask($0.detail))" }
                } else {
                    lines.append("Installed: no")
                }
                return lines.joined(separator: "\n")
            }
        }.value
        var text = ["# Nuviko diagnostic report", "Made: \(Log.stamp.string(from: Date()))", ""]
        text += ["## " + L("This Mac")] + system().map { "\($0.label): \($0.value)" } + [""]
        text += ["## Nuviko"] + nuviko().map { "\($0.label): \($0.value)" } + [""]
        text += appLines.flatMap { [$0, ""] }
        text += ["## Log (\(entries.count))"] + entries.map(\.line)
        return text.joined(separator: "\n")
    }

    /// Asks where, and saves the report there.
    @MainActor static func export(only app: CatalogApp? = nil) async {
        let text = await report(only: app)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.dateFormat = "yyyy-MM-dd-HHmm"
        panel.nameFieldStringValue = "Nuviko-\(app?.name ?? "diagnose")-\(day.string(from: Date())).txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            Log.info(.app, "Diagnostic report saved\(app.map { " for \($0.name)" } ?? "")")
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            Hub.shared.message = L("The report could not be saved.")
            Log.error(.app, "Could not save the diagnostic report", error: error)
        }
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

extension URL {
    var modificationDate: Date? { (try? resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate }
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
