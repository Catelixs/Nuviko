# Nuviko: notes for Claude

Nuviko is part of the **Catelixs app family**: free, open-source macOS apps under the GitHub organisation `catelixs`,
all in `~/Documents/Apps`: **Nuviko** (the hub that installs and updates them all), **Velieko** (folder `LiveWallpaper`),
**Curviko**, **Widiko**, **Ikooniko** and later **Dockiko**. The owner writes in Dutch: answer in Dutch.

## Family rules
- SwiftPM with the Command Line Tools only, no Xcode. `typealias Local = SwiftUI.State`. Bundle ID `io.github.catelixs.<name>`.
- Every text through `L("English")` with a Dutch entry; the tests check that every text is translated.
- No tracking, no accounts, nothing is counted. Nothing goes online that the user did not ask for.
- Releases: `<Name>.dmg` + `.sha256` on GitHub; Nuviko checks the SHA-256 digest. Only release when the owner says so,
  after a bug hunt over the whole app.
- Shared files are copied as they are from `~/Documents/Apps/Nuviko/Shared/` (`NuvikoFamily.swift`, `NuvikoOffline.swift`).
  Change them there, never only in one app, and copy the new version to every app.
- Icons never look like a well-known logo.
- Several Claude chats work in this folder family, one per app. Do not commit or push in another app's folder.

## Offline: always say so, kindly
When something needs the internet and the Mac is offline, the app tells the user at that spot instead of showing
an error, an empty box or a spinner that never stops. Use `NuvikoOffline.swift` (the copy in `Sources/Nuviko/`):

```swift
OfflineNotice(.weather)                 // an orange "You are offline" bar, only while offline; it goes away by itself
OfflineNotice(.updates, dutch: isDutch) // follow the language of the app
OfflineNotice(.other(en: "…", nl: "…"))
if NuvikoOnline.shared.isOnline { … }  // in code: skip a question that cannot work now, and try again once online
```

Test without going offline: start a debug build with `NUVIKO_OFFLINE=1`. Everything that works offline stays silent.

## What needs the internet in Nuviko
- Installing and updating: the library and the updates page show `OfflineNotice(.downloads)` and grey out Install/Update while offline.
- Back online after a failed check: Nuviko asks GitHub again by itself.
- During a GitHub break (60 questions an hour without an account) Nuviko shows the last answers it remembers, also "Coming soon".

## Nuviko itself
- Own downloads do not count (`own-downloads.json` in Nuviko's data folder). A test that downloads a real release of an app
  from GitHub counts there too: avoid it (use `NUVIKO_GITHUB` with answers of your own), or add the download to that file.
- `Shared/` is the source of the shared files for every app; Nuviko compiles its own copies in `Sources/Nuviko/`.
- Release flow and test hooks: see `docs/ONTWIKKELING.md` and `docs/RELEASE-NUVIKO.md`.
