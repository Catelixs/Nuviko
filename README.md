<div align="center">

<img src="docs/images/icon.png" width="128" alt="Nuviko icon">

# Nuviko

**All our Mac apps in one place.**<br>
Install, open and update every app of the family from one calm window.

[![Latest version](https://img.shields.io/github/v/release/Catelixs/Nuviko?label=version&color=3b82f6)](https://github.com/Catelixs/Nuviko/releases/latest)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-555?logo=apple&logoColor=white)
![Apple Silicon and Intel](https://img.shields.io/badge/Apple%20Silicon%20%26%20Intel-✓-555)
[![Licence GPL-3.0](https://img.shields.io/badge/licence-GPL--3.0-555)](LICENSE)
![No tracking](https://img.shields.io/badge/tracking-none-22c55e)

**English** · [Nederlands](README.nl.md)

### [⬇︎ Download Nuviko](https://github.com/Catelixs/Nuviko/releases/latest/download/Nuviko.dmg)

Free · no account · in beta

<img src="docs/images/library-en.png" width="760" alt="The App Library in Nuviko">

</div>

## The family

| | App | What it does | |
|:---:|---|---|---|
| <img src="docs/images/apps/Velieko.png" width="48"> | **[Velieko](https://github.com/Catelixs/Velieko)** | Live wallpapers: your own videos and photos, or calm moving landscapes, with a clock if you like. | ✅ Available |
| <img src="docs/images/apps/Curviko.png" width="48"> | **[Curviko](https://github.com/Catelixs/Curviko)** | Your own cursors, trails, motion blur, click effects and a little buddy that follows your mouse. | ✅ Available |
| <img src="docs/images/apps/Widiko.png" width="48"> | **[Widiko](https://github.com/Catelixs/Widiko)** | Desktop widgets you design yourself: clocks, weather, calendar, photos and more. | ✅ Available |
| <img src="docs/images/apps/Ikooniko.png" width="48"> | **[Ikooniko](https://github.com/Catelixs/Ikooniko)** | Other icons for your apps and folders, and packs that restyle your whole Mac at once. | ✅ Available |
| <img src="docs/images/apps/Dockiko.png" width="48"> | **Dockiko** | Themes and more ways to give the Dock of your Mac a look of its own. | 🔜 Soon |

New apps show up in Nuviko by themselves, without a new version of Nuviko.

## Install

1. Download and open **Nuviko.dmg**, and drag **Nuviko** to **Applications**.
2. Open Nuviko. macOS says it *could not verify* Nuviko. Click **Done**.
3. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

That's it. You only do this once: **the apps you install with Nuviko open without the warning.**

<details>
<summary><b>Why does macOS warn?</b></summary>

Apple only trusts apps from developers with a paid developer account who send every version to Apple. Nuviko is a free hobby project without that account. All the code is here, so anyone can check it or build the app themselves.
</details>

## What it does

| | |
|---|---|
| ⬇️ **Install with one click** | Downloads the app from its GitHub release, checks it against GitHub's SHA-256 and puts it in Applications. |
| 🔄 **Updates** | Looks once a day. **Update all** in one go; an open app closes for a moment and comes back with all its settings. Or let Nuviko do it by itself. |
| ↩️ **Back in one click** | The previous version is kept at every update. Doesn't the new one work out? Put the old one back, even without internet. |
| 📦 **Forgotten downloads** | An app you downloaded yourself and left in Downloads? Nuviko moves it to Applications, or trashes the extra copy. |
| 🎨 **One style everywhere** | Pick a theme and give it to all apps with one click. Nine themes, your own colours and progress bar. |
| 🧭 **Menu bar** | The number of updates and every app one click away. |
| 🇳🇱 **English and Dutch** | Follows your Mac, or choose yourself. |

## Privacy

**No account, no ads, no tracking, nothing is counted.** Nuviko only asks GitHub for the list of apps and their newest versions, and downloads the apps you choose from there. Like every website, GitHub sees your IP address. You can turn the daily check off.

## Support

Nuviko and every app of the family are free and stay free. Like them? You can treat us:

[![Buy us a coffee on Ko-fi](https://img.shields.io/badge/☕%20Buy%20us%20a%20coffee-Ko--fi-ff5e5b)](https://ko-fi.com/catelixs)

Found a problem or have an idea? [Open an issue](https://github.com/Catelixs/Nuviko/issues).

<details>
<summary><b>For developers</b></summary>

### Build

Needs macOS 13 or newer and the Command Line Tools (`xcode-select --install`); Xcode is not required.

```sh
Scripts/build-app.sh   # makes .build/Nuviko.app
Scripts/make-dmg.sh    # makes dist/Nuviko.dmg
swift test
```

### Adding an app

Nuviko reads [`catalog.json`](catalog.json) from this repository, so a new app shows up without a new Nuviko. Add an entry with its `id`, `name`, `bundleID` and `repository`; every release of the app needs a disk image called `<name>.dmg`. For safety Nuviko only accepts apps from `catelixs/` with a bundle ID that starts with `io.github.catelixs.`. More in [docs/ONTWIKKELING.md](docs/ONTWIKKELING.md) (Dutch).
</details>

## Licence

GPL-3.0. Not affiliated with Apple or GitHub.
