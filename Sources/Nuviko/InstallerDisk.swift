import AppKit

/// The disk "Nuviko" that macOS puts on the desktop when you open Nuviko.dmg. Once Nuviko runs from another place
/// (Applications), that disk has done its work: Nuviko ejects it, so it does not stay on the desktop.
enum InstallerDisk {
    /// Looks a moment after the start, so the window comes first.
    static func ejectLeftOver() {
        // Opened straight from the download, Nuviko may still run from that disk, also when macOS shows another path.
        guard !AppInfo.isTest, !AppInfo.isRunningFromDownload else { return }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 3) {
            let keys: [URLResourceKey] = [.volumeIsReadOnlyKey, .volumeIsEjectableKey, .volumeIsInternalKey]
            for volume in FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? [] {
                guard let values = try? volume.resourceValues(forKeys: Set(keys)), values.volumeIsReadOnly == true,
                      values.volumeIsInternal != true, isLeftOver(volume) else { continue }
                DispatchQueue.main.async {
                    do {
                        try NSWorkspace.shared.unmountAndEjectDevice(at: volume)
                        Log.info(.app, "Ejected the disk Nuviko was installed from")
                    } catch {
                        // Still in use, for example a Finder window on it: then it simply stays.
                        Log.info(.app, "The disk Nuviko was installed from could not be ejected")
                    }
                }
            }
        }
    }

    /// Only the disk image of Nuviko itself: a folder in /Volumes with Nuviko.app of this bundle ID and the link to
    /// Applications beside it, and not the copy that is running now.
    static func isLeftOver(_ volume: URL) -> Bool {
        guard volume.path.hasPrefix("/Volumes/") || AppInfo.isTest else { return false }
        let app = volume.appendingPathComponent("\(AppInfo.name).app")
        guard app.standardizedFileURL != Bundle.main.bundleURL.standardizedFileURL,
              let id = Bundle(url: app)?.bundleIdentifier, id == AppInfo.bundleID,
              let link = try? FileManager.default.destinationOfSymbolicLink(atPath: volume.appendingPathComponent("Applications").path),
              link == "/Applications" else { return false }
        // Nothing else on it than what make-dmg.sh puts there.
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: volume.path)) ?? []).filter { !$0.hasPrefix(".") }
        return Set(names).isSubset(of: ["\(AppInfo.name).app", "Applications"])
    }
}
