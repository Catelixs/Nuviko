<div align="center">

<img src="docs/images/icon.png" width="128" alt="Icoon van Nuviko">

# Nuviko

**Al onze apps op één plek.** Installeer, open en werk Velieko, Curviko en Widiko bij vanuit één venster, en straks ook Ikooniko en Dockiko.

[English](README.md) · **Nederlands**

> **Bèta:** Nuviko is nog in bèta. Er kan nog van alles veranderen en niet alles werkt misschien al. Iets gevonden? [Laat het ons weten](https://github.com/catelixs/Nuviko/issues).

### [⬇︎ Download Nuviko](https://github.com/catelixs/Nuviko/releases/latest/download/Nuviko.dmg)

macOS 13 of nieuwer · Apple Silicon en Intel · gratis

<img src="docs/images/library-nl.png" width="720" alt="De App-bibliotheek in Nuviko">

</div>

## Installeren

1. Download en open **Nuviko.dmg**.
2. Sleep **Nuviko** naar **Apps** (Applications).
3. Open Nuviko. macOS zegt dat het *niet kon verifiëren* dat Nuviko vrij is van malware. Klik op **Gereed** (niet op *Verplaats naar prullenmand*).
4. Ga naar **Systeeminstellingen → Privacy en beveiliging**, scrol naar beneden en klik op **Toch openen** bij Nuviko. Bevestig met je wachtwoord of Touch ID.

Dit doe je maar één keer, en alleen voor Nuviko: **de apps die je met Nuviko installeert, openen zonder de waarschuwing.**

**Waarom die waarschuwing?** Apple vertrouwt alleen apps van ontwikkelaars die betalen voor een ontwikkelaarsaccount en elke versie naar Apple sturen om te laten controleren. Nuviko is een gratis hobbyproject zonder dat account. Alle code staat hier, dus iedereen kan hem nakijken of de app zelf bouwen.

## Wat kan het?

- **Home**: je apps één klik weg (de laatst gebruikte eerst), wat er bijgewerkt kan worden, en apps die je nog niet hebt.
- **App-bibliotheek** met elke app van de familie: Velieko, Curviko en Widiko, straks Ikooniko en Dockiko, en nieuwe zodra ze uitkomen. Zoek en filter, en open de pagina van een app voor schermafbeeldingen, wat hij kan, de versiegeschiedenis en de grootte.
- **Installeren met één klik.** Nuviko downloadt de app uit de GitHub-release, controleert hem met de SHA-256 die GitHub berekende, en zet hem in Apps.
- **Updates**: Nuviko kijkt één keer per dag. **Werk alles bij** werkt alle apps in één keer bij; een app die open is, gaat eerst dicht en komt vanzelf terug, met al zijn instellingen. Je kunt Nuviko updates ook zelf laten installeren, voor apps die op dat moment niet open zijn.
- **Wat is er nieuw**: de notities van een release, vóór je bijwerkt. Op de pagina Updates ook de geschiedenis, en **Probeer opnieuw** als iets niet lukte.
- **Openen, tonen in Finder, een probleem melden of verwijderen**: verwijderen zet de app in de prullenmand. Je kiest zelf of je instellingen blijven; je eigen bestanden, zoals video's, blijven altijd.
- **Terug als er iets misgaat**: Nuviko bewaart bij elke update de vorige versie, en zet die met één klik terug. Ook oudere versies uit de geschiedenis kun je terugzetten; die app wordt dan niet meer vanzelf bijgewerkt tot jij dat zegt.
- **Eén stijl voor al je apps**: kies een thema en geef het met één klik aan Velieko, Curviko, Widiko en Ikooniko.
- **Menubalk**: het aantal updates, en elke app één klik weg. Of alleen het icoon, of helemaal geen icoon.
- **Maak hem van jezelf**: kies met welke pagina Nuviko opent, grote of compacte kaarten, sleep de apps in je eigen volgorde of verberg wat je niet gebruikt, kies hoe de voortgangsbalk eruitziet (lijn, balk, ring of vormen, golvend als je wilt, in je eigen kleur of verloop), en bewaar je eigen stijlen en deel ze als bestand.
- **Negen thema's** voor het venster, dezelfde als in de andere apps, en neem met één klik het uiterlijk van een van hen over.
- **Engels en Nederlands.**

## Privacy

Geen account, geen advertenties, geen tracking. Nuviko vraagt GitHub alleen naar de lijst met apps en hun nieuwste versies, en downloadt daar de apps die je kiest. Zoals elke website ziet GitHub je IP-adres. Je kunt het dagelijkse zoeken uitzetten.

## Een app toevoegen

Nuviko leest [`catalog.json`](catalog.json) uit deze repository, dus een nieuwe app verschijnt zonder nieuwe Nuviko. Meer in [docs/ONTWIKKELING.md](docs/ONTWIKKELING.md).

## Bouwen

Nodig: macOS 13 of nieuwer en de Command Line Tools (`xcode-select --install`); Xcode is niet nodig.

```sh
Scripts/build-app.sh   # maakt .build/Nuviko.app
Scripts/make-dmg.sh    # maakt dist/Nuviko.dmg
swift test
```

## Licentie

GPL-3.0. Niet verbonden aan Apple of GitHub.
