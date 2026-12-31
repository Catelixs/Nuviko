<div align="center">

<a href="https://github.com/Catelixs/Nuviko/releases/latest"><img src="docs/images/readme/hero-en.svg" width="100%" alt="Nuviko: all our Mac apps, one place. Home, with your apps in one list and the ones you do not have yet below it"></a>

# Nuviko

**All our Mac apps in one place.**

[![The 2027 update is out: a calm new look for every app](https://img.shields.io/badge/✨%202027%20update-out%20now-8b5cf6?style=for-the-badge)](https://github.com/Catelixs/Nuviko/releases/latest)

[![Download Nuviko](https://img.shields.io/github/v/release/Catelixs/Nuviko?style=for-the-badge&label=Download&color=1d6dff)](https://github.com/Catelixs/Nuviko/releases/latest/download/Nuviko.dmg)
[![macOS 13 or newer](https://img.shields.io/badge/macOS-13%2B-14152b?style=for-the-badge&logo=apple&logoColor=white)](#install)
[![Ko-fi](https://img.shields.io/badge/Support-Ko--fi-ff5e5b?style=for-the-badge&logo=kofi&logoColor=white)](https://ko-fi.com/catelixs)

Free · open source · no account · no tracking · Apple silicon and Intel · in beta

**English** · [Nederlands](README.nl.md)

</div>

We make small, free apps that give your Mac a look of its own: moving wallpapers, other cursors, widgets, icons. **Nuviko is where they come together.** Pick what you like, install it with one click, and never think about updates again.

## Meet the family

| | App | What it does | |
|:---:|---|---|---|
| <img src="docs/images/apps/Velieko.png" width="48"> | **[Velieko](https://github.com/Catelixs/Velieko)** | Live wallpapers: your own videos and photos, or calm moving landscapes, with a clock if you like. | ✅&nbsp;Available |
| <img src="docs/images/apps/Curviko.png" width="48"> | **[Curviko](https://github.com/Catelixs/Curviko)** | Your own cursors, trails, motion blur, click effects and a little buddy that follows your mouse. | ✅&nbsp;Available |
| <img src="docs/images/apps/Widiko.png" width="48"> | **[Widiko](https://github.com/Catelixs/Widiko)** | Desktop widgets you design yourself: clocks, weather, calendar, photos and more. | ✅&nbsp;Available |
| <img src="docs/images/apps/Ikooniko.png" width="48"> | **[Ikooniko](https://github.com/Catelixs/Ikooniko)** | Other icons for your apps and folders, and packs that restyle your whole Mac at once. | ✅&nbsp;Available |
| <img src="docs/images/apps/Dockiko.png" width="48"> | **[Dockiko](https://github.com/Catelixs/Dockiko)** | A Dock of your own, with looks, animations and tidy groups, next to the Dock of your Mac or in its place. | ✅&nbsp;Available |

New apps show up in Nuviko by themselves.

## What Nuviko does for you

<img src="docs/images/readme/updates-en.svg" width="100%" alt="Everything updated with one click: Home with two updates ready">

**Home tells you in one sentence how things stand.** *Update all* does them in one go, and you see how far each one is. Nuviko looks once a day, and can also do it by itself for apps that are not open.

<br>

<img src="docs/images/readme/style-en.svg" width="100%" alt="One style for every app: the App style page with nine themes">

Choose a theme, colours, corners, letters and even the progress bar. **One click gives the style to your other apps too.** Don't like it? Back to the standard, with undo.

<br>

<img src="docs/images/readme/back-en.svg" width="100%" alt="Changed your mind? Put the previous version back from the page of the app">

Every update keeps the version you had. One click puts it back, and your settings stay.

<details>
<summary><b>Everything else it can do</b></summary>

- **Try them all:** one click installs every app you don't have yet. Nothing opens by itself.
- **Find anything with ⌘F:** settings, pages and apps, in English and Dutch.
- **Checked before it is installed:** every download is compared with GitHub's SHA-256, and the signature and the app itself are checked too.
- **Forgotten downloads:** an app you left in Downloads? Nuviko moves it to Applications, or puts the extra copy in the Trash.
- **Menu bar:** the number of updates and every app one click away.
- **Your own order:** drag your apps the way you like, and hide what you don't use.
- **Know how much room it takes:** the size is there before you install, and after.
- **Buttons that explain themselves:** hold your mouse still over a button, slider or switch and read what it does.
- **Your styles:** save the look you made, or share it as a file.
- **English and Dutch:** follows your Mac, or choose yourself.
</details>

## Install

1. Download and open **Nuviko.dmg**, and drag **Nuviko** to **Applications**.
2. Open Nuviko. macOS says it *could not verify* Nuviko. Click **Done**.
3. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

That's it. You only do this once: **the apps you install with Nuviko open without the warning.**

<details>
<summary><b>Why does macOS warn?</b></summary>

Apple only trusts apps from developers with a paid developer account who send every version to Apple. Nuviko is a free hobby project without that account. All the code is here, so anyone can check it or build the app themselves.
</details>

## Privacy

**No account, no ads, no tracking, nothing is counted.** Nuviko only asks GitHub for the list of apps, their pictures and newest versions, and downloads the apps you choose from there. Like every website, GitHub sees your IP address. You can turn the daily check off.

## Say hello

| | |
|---|---|
| 🐛 **Something wrong?** | [Report a problem](https://github.com/Catelixs/Nuviko/issues/new/choose) |
| 💡 **An idea?** | [Tell us](https://github.com/Catelixs/Nuviko/issues/new/choose) |
| ☕ **Like it?** | Everything is free and stays free. You can [buy us a coffee](https://ko-fi.com/catelixs), or give Nuviko a star. |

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
