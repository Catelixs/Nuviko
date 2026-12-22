# Plan: veiligheidscheck van alle apps

Status: eerste ronde gedaan op 22 december 2026 (zie Uitkomst onderaan). Doel: niemand kan via een van de apps iets doen wat niet de bedoeling is.
Werkwijze per app: nalopen, rapporteren, veilig fixen, tests/self-test, bouwen. Niets online zetten zonder akkoord.

## Waar het mis kan gaan (de "deuren" naar buiten)

Bij een eerste zoektocht gevonden: dit zijn de plekken waar iets van buiten de app binnenkomt of iets wordt uitgevoerd.

| App | Bestanden om na te lopen |
|---|---|
| Velieko (LiveWallpaper) | VeliekoApp, Sharing, Widiko, PauseController, SystemVideo, ClockExtras, Updater, SelfTest, Scripts/build-app.sh |
| Curviko | Automation, Updater |
| Widiko | Neighbour, Weather, Updater |
| Ikooniko (Iconiko) | Library, Packs, IconFile, Updater |
| Alle vier | NuvikoLink.swift (gedeeld) |

## Wat we per deur controleren

1. **Updaters (alle vier).** Het belangrijkste punt: kan een nep-update binnenkomen?
   - Alleen https en alleen `github.com/catelixs/<App>`, ook na een redirect.
   - SHA-256 van GitHub controleren, en weigeren als die ontbreekt (zoals Nuviko al doet).
   - Bundle ID en handtekening van de nieuwe app controleren vóór het vervangen. Bij een fout alles terugzetten.
   - Het herstart-script (`/bin/sh`): paden altijd als argument doorgeven, nooit in de commandotekst plakken.
2. **Shell-commando's (`Process`).** Nergens tekst van buiten (bestandsnamen, instellingen, meldingen) in een
   commando plakken. Alleen vaste programma's met argumenten.
3. **Meldingen tussen apps** (DistributedNotificationCenter: NuvikoLink, Widiko-buren, Velieko ↔ Widiko).
   Elk programma op de Mac kan zo'n melding sturen. Daarom:
   - alleen onschuldige dingen laten gebeuren (een thema, een status), nooit bestanden schrijven, iets openen of uitvoeren;
   - elke waarde controleren tegen een vaste lijst; lengte beperken; niet laten crashen op rare invoer.
4. **Bestanden openen** (Ikooniko-iconenpakketten, Velieko-video's en delen, Curviko-cursors):
   - een kapot of heel groot bestand mag niet laten crashen of vastlopen;
   - een zip of pakket met `../` of symlinks mag niet buiten de eigen map schrijven;
   - Ikooniko: iconen op apps zetten alleen op wat de gebruiker zelf kiest.
5. **Internet** (Widiko-weer, Velieko-delen): alleen https, alleen de bedoelde servers, geen persoonlijke gegevens
   meesturen behalve wat nodig is (bijv. alleen een grove plaats voor het weer). Past bij de belofte "geen tracking".
6. **Automatisering** (Curviko Automation): wat kan een ander programma of script laten doen? Alleen het bedoelde.
7. **Logs en zelftests:** geen thuismap, gebruikersnaam, token of locatie in logs; zelftests nooit op echte gegevens.
8. **Rechten:** geen enkele app vraagt meer rechten dan nodig (toegankelijkheid, schermopname, locatie). Is een recht
   niet nodig, dan weg.

## Volgorde (volgende sessies)

1. NuvikoLink.swift (gedeeld, kleine klus, raakt alles).
2. De vier Updaters (grootste risico).
3. Per app de overige deuren: Velieko, Ikooniko, Curviko, Widiko.
4. Daarna Nuviko zelf (zie PLAN-EEN-APP.md, bugjacht) en de omzetting naar één app.

Let op: Iconiko had al eigen wijzigingen die nog niet gecommit zijn; daar voorzichtig mee omgaan.

Startzin voor een nieuwe chat: "lees docs/PLAN-VEILIGHEID-APPS.md en begin bij stap 1".

## Uitkomst eerste ronde (22 december 2026)

In orde bevonden:
- Updaters van alle vier: SHA-256 van GitHub verplicht, handtekening, bundle ID en versie gecontroleerd vóór vervangen.
- Meldingen: elke app controleert de themanaam tegen de eigen lijst; de Widiko-klok gaat door de controles voor
  kapotte bestanden.
- Velieko delen: paden, aantal bestanden en symlinks gecontroleerd. Ikooniko-pakketten: grootte, aantal, symlinks.
- `ditto` schrijft `../`-items niet buiten de doelmap (getest).
- Widiko-weer: alleen een afgeronde plaats (~1 km), via https. Curviko luistert alleen naar licht/donker van macOS.
- Ikooniko-beheerdersscript: paden goed tussen aanhalingstekens.

Aangepast:
- NuvikoLink: antwoordt hoogstens één keer per seconde (tegen spam) en neemt alleen letters, cijfers, - en _ aan.
  In alle vier de apps gezet.
- Curviko: `CURVIKO_UPDATE_TEST` werkt alleen nog in een debug-build (de andere drie hadden dat al).
- Ikooniko: als beheerder eerst het oude icoonbestand weghalen, zodat `cp` nooit een neergezette link volgt.
- Velieko: deelbestanden die uitgepakt groter dan 2 GB worden, worden geweigerd (zip-bom).

Nog te doen: Nuviko zelf (PLAN-EEN-APP.md), en later Developer ID-ondertekening plus notarisatie, zodat de updaters ook
kunnen controleren dat een update echt van jou is (nu alleen ad-hoc ondertekend).
