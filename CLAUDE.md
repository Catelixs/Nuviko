# Nuviko: notes for Claude

Nuviko is part of the **Catelixs app family**. The family rules (releasing, translations, shared files, no tracking)
are in `~/Documents/Apps/CLAUDE.md`, which Claude reads too: this file only holds what is special to Nuviko.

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
