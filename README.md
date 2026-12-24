<div align="center">

<img src="docs/images/icon.png" width="128" alt="Nuviko icon">

# Nuviko

**All our apps in one place.** Install, open and update Velieko, Curviko and Widiko from one window, and soon Ikooniko and Dockiko too.

**English** · [Nederlands](README.nl.md)

> **Beta:** Nuviko is still in beta. Things can change and something may not work yet. Found a problem? [Let us know](https://github.com/catelixs/Nuviko/issues).

### [⬇︎ Download Nuviko](https://github.com/catelixs/Nuviko/releases/latest/download/Nuviko.dmg)

macOS 13 or newer · Apple Silicon and Intel · free

<img src="docs/images/library-en.png" width="720" alt="The App Library in Nuviko">

</div>

## Install

1. Download and open **Nuviko.dmg**.
2. Drag **Nuviko** to **Applications**.
3. Open Nuviko. macOS says it *could not verify* that Nuviko is free of malware. Click **Done** (not *Move to Trash*).
4. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to Nuviko. Confirm with your password or Touch ID.

You only do this once, and only for Nuviko: **the apps you install with Nuviko open without the warning.**

**Why the warning?** Apple only trusts apps from developers who pay for a developer account and send every version to Apple to be checked. Nuviko is a free hobby project without that account. All the source code is here, so anyone can check it or build the app themselves.

## What can it do?

- **Home**: your apps one click away (the one you used last first), what can be updated, and apps you don't have yet.
- **App Library** with every app of the family: Velieko, Curviko and Widiko, soon Ikooniko and Dockiko, and new ones as soon as they come out. Search and filter, and open the page of an app for screenshots, what it does, its version history and size.
- **Install with one click.** Nuviko downloads the app from its GitHub release, checks it against the SHA-256 that GitHub calculated, and puts it in Applications.
- **Updates**: Nuviko looks once a day. **Update all** updates every app at once; an app that is open is closed first and comes back by itself, with all its settings. You can also let Nuviko install updates by itself, for apps that are not open at that moment.
- **What's new**: the notes of a release before you update. The Updates page also has the history, and **Try again** when something did not work.
- **Open, show in Finder, report a problem or remove**: remove puts the app in the Trash. You choose whether your settings stay; your own files, such as videos, always stay.
- **Back when something goes wrong**: Nuviko keeps the previous version at every update and puts it back with one click. You can also go back to older versions from the history; that app then stops updating by itself until you say so.
- **One style for all your apps**: choose a theme and give it to Velieko, Curviko, Widiko and Ikooniko with one click.
- **Menu bar**: the number of updates, and every app one click away. Or only the icon, or no icon at all.
- **Make it yours**: choose the page Nuviko opens with, large or compact cards, drag the apps into your own order or hide the ones you don't use, choose how the progress bar looks (line, bar, ring or shapes, wavy if you like, in your own colour or gradient), and save your own styles and share them as a file.
- **Nine themes** for the window, the same as in the other apps, and take over the look of one of them with one click.
- **English and Dutch.**

## Privacy

No account, no ads, no tracking. Nuviko only asks GitHub for the list of apps and their newest versions, and downloads the apps you choose from there. Like every website, GitHub sees your IP address. You can turn the daily check off.

## Adding an app

Nuviko reads [`catalog.json`](catalog.json) from this repository, so a new app shows up without a new Nuviko. Add an entry with its `id`, `name`, `bundleID` and `repository`; every release of the app needs a disk image called `<name>.dmg`. For safety Nuviko only accepts apps from `catelixs/` with a bundle ID that starts with `io.github.catelixs.`. More in [docs/ONTWIKKELING.md](docs/ONTWIKKELING.md) (Dutch).

## Build

Needs macOS 13 or newer and the Command Line Tools (`xcode-select --install`); Xcode is not required.

```sh
Scripts/build-app.sh   # makes .build/Nuviko.app
Scripts/make-dmg.sh    # makes dist/Nuviko.dmg
swift test
```

## Support

Nuviko and the apps are free and stay free. If you like them, you can [buy us a coffee on Ko-fi](https://ko-fi.com/catelixs).

## Licence

GPL-3.0. Not affiliated with Apple or GitHub.
