<div align="center">

<img src="docs/images/icon.png" width="128" alt="Icoon van Nuviko">

# Nuviko

**Al onze Mac-apps op één plek.**<br>
Installeer, open en werk elke app van de familie bij vanuit één rustig venster.

[![Nieuwste versie](https://img.shields.io/github/v/release/Catelixs/Nuviko?label=versie&color=3b82f6)](https://github.com/Catelixs/Nuviko/releases/latest)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-555?logo=apple&logoColor=white)
![Apple Silicon en Intel](https://img.shields.io/badge/Apple%20Silicon%20%26%20Intel-✓-555)
[![Licentie GPL-3.0](https://img.shields.io/badge/licentie-GPL--3.0-555)](LICENSE)
![Geen tracking](https://img.shields.io/badge/tracking-geen-22c55e)

[English](README.md) · **Nederlands**

### [⬇︎ Download Nuviko](https://github.com/Catelixs/Nuviko/releases/latest/download/Nuviko.dmg)

Gratis · geen account · in bèta

<img src="docs/images/library-nl.png" width="760" alt="De App-bibliotheek in Nuviko">

</div>

## De familie

| | App | Wat het doet | |
|:---:|---|---|---|
| <img src="docs/images/apps/Velieko.png" width="48"> | **[Velieko](https://github.com/Catelixs/Velieko)** | Bewegende achtergronden: je eigen video's en foto's, of rustige bewegende landschappen, met een klok als je wilt. | ✅ Beschikbaar |
| <img src="docs/images/apps/Curviko.png" width="48"> | **[Curviko](https://github.com/Catelixs/Curviko)** | Je eigen cursors, sporen, bewegingsonscherpte, klikeffecten en een maatje dat je muis volgt. | ✅ Beschikbaar |
| <img src="docs/images/apps/Widiko.png" width="48"> | **[Widiko](https://github.com/Catelixs/Widiko)** | Bureaubladwidgets die je zelf ontwerpt: klokken, weer, agenda, foto's en meer. | ✅ Beschikbaar |
| <img src="docs/images/apps/Ikooniko.png" width="48"> | **[Ikooniko](https://github.com/Catelixs/Ikooniko)** | Andere iconen voor je apps en mappen, en pakketten die je hele Mac in één keer een nieuwe stijl geven. | ✅ Beschikbaar |
| <img src="docs/images/apps/Dockiko.png" width="48"> | **Dockiko** | Thema's en meer manieren om het Dock van je Mac een eigen uiterlijk te geven. | 🔜 Binnenkort |

Nieuwe apps verschijnen vanzelf in Nuviko, zonder nieuwe versie van Nuviko.

## Installeren

1. Download en open **Nuviko.dmg**, en sleep **Nuviko** naar **Programma's**.
2. Open Nuviko. macOS zegt dat het Nuviko *niet kon verifiëren*. Klik op **Gereed**.
3. Open **Systeeminstellingen → Privacy en beveiliging**, scrol omlaag en klik op **Open toch**.

Klaar. Dit doe je maar één keer: **de apps die je met Nuviko installeert, openen zonder waarschuwing.**

<details>
<summary><b>Waarom waarschuwt macOS?</b></summary>

Apple vertrouwt alleen apps van ontwikkelaars met een betaald ontwikkelaarsaccount die elke versie naar Apple sturen. Nuviko is een gratis hobbyproject zonder dat account. Alle code staat hier, dus iedereen kan het nakijken of de app zelf bouwen.
</details>

## Wat het doet

| | |
|---|---|
| ⬇️ **Installeren met één klik** | Downloadt de app van zijn GitHub-release, controleert hem met de SHA-256 van GitHub en zet hem in Programma's. |
| 🔄 **Updates** | Kijkt één keer per dag. **Alles bijwerken** in één keer; een geopende app gaat even dicht en komt terug met al zijn instellingen. Of laat Nuviko het zelf doen. |
| ↩️ **Terug met één klik** | Bij elke update blijft de vorige versie bewaard. Bevalt de nieuwe niet? Zet de oude terug, ook zonder internet. |
| 📦 **Vergeten downloads** | Een app die je zelf downloadde en in Downloads liet staan? Nuviko zet hem in Programma's, of gooit de extra kopie weg. |
| 🎨 **Eén stijl overal** | Kies een thema en geef het met één klik aan alle apps. Negen thema's, je eigen kleuren en voortgangsbalk. |
| 🧭 **Menubalk** | Het aantal updates en elke app met één klik. |
| 🇳🇱 **Nederlands en Engels** | Volgt je Mac, of kies zelf. |

## Privacy

**Geen account, geen advertenties, geen tracking, er wordt niets geteld.** Nuviko vraagt GitHub alleen naar de lijst met apps en hun nieuwste versies, en downloadt daar de apps die jij kiest. Zoals elke website ziet GitHub je IP-adres. De dagelijkse controle kun je uitzetten.

## Steunen

Nuviko en alle apps van de familie zijn gratis en blijven gratis. Vind je ze fijn? Dan kun je ons trakteren:

[![Trakteer ons op een koffie via Ko-fi](https://img.shields.io/badge/☕%20Trakteer%20op%20een%20koffie-Ko--fi-ff5e5b)](https://ko-fi.com/catelixs)

Een probleem of een idee? [Meld het hier](https://github.com/Catelixs/Nuviko/issues).

<details>
<summary><b>Voor ontwikkelaars</b></summary>

### Bouwen

Nodig: macOS 13 of nieuwer en de Command Line Tools (`xcode-select --install`); Xcode is niet nodig.

```sh
Scripts/build-app.sh   # maakt .build/Nuviko.app
Scripts/make-dmg.sh    # maakt dist/Nuviko.dmg
swift test
```

### Een app toevoegen

Nuviko leest [`catalog.json`](catalog.json) uit deze repository, dus een nieuwe app verschijnt zonder nieuwe Nuviko. Voeg een regel toe met `id`, `name`, `bundleID` en `repository`; elke release van de app heeft een schijfkopie `<naam>.dmg` nodig. Voor de veiligheid neemt Nuviko alleen apps aan van `catelixs/` met een bundle-ID die begint met `io.github.catelixs.`. Meer in [docs/ONTWIKKELING.md](docs/ONTWIKKELING.md).
</details>

## Licentie

GPL-3.0. Niet verbonden aan Apple of GitHub.
