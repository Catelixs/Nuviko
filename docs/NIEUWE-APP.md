# Een nieuwe app aan Nuviko toevoegen

Zo komt een nieuwe app (zoals Dockiko) in Nuviko, ook bij mensen die al een oudere Nuviko hebben.

## In de nieuwe app

1. **Bundle ID** `io.github.catelixs.<naam in kleine letters>` en repository `catelixs/<Naam>`. Andere neemt Nuviko niet aan.
2. **Instellingen** in `~/Library/Application Support/<Naam>`, een cache in `~/Library/Caches/<Naam>`. Dan kan Nuviko ze
   netjes verwijderen als iemand daarvoor kiest.
3. **`--background`** verstaan: dan start de app zonder venster. Nuviko opent een app zo na een update.
4. **Nuviko Link**: kopieer `Shared/NuvikoLink.swift` en roep `NuvikoLink.start` aan (zie `docs/KOPPELING.md`).
5. **Release** op GitHub met een schijfkopie die precies `<Naam>.dmg` heet, ondertekend (ad hoc mag). GitHub berekent zelf
   de SHA-256; zonder die vingerafdruk installeert Nuviko niets.

## In Nuviko

1. **`catalog.json`** op `main`: voeg de app toe met minstens `id`, `name`, `bundleID` en `repository`, en liefst `slogan`,
   `summary`, `features`, `minimumSystem`, `symbol`, `colours` en een `iconURL` op `githubusercontent.com`. Bestaande
   Nuviko's zien de app daarna vanzelf.
2. Bij de volgende versie van Nuviko: zet de app ook in `Catalog.builtIn`, en een icoon van 256 px in
   `Resources/Icons/<Naam>.png`.
3. Draai `swift test`: een test controleert of `catalog.json` klopt.

Zonder release staat de app in Nuviko als "Binnenkort".

## De familie-popup (Shared/NuvikoFamily.swift)

Wie één app los downloadt, ziet bij de derde start één keer welke andere apps er zijn, met Nuviko bovenaan. Nooit als
Nuviko al geïnstalleerd is, en er gaat niets online tot iemand op een link klikt.

- Zet een nieuwe app in de lijst `apps` in `Shared/NuvikoFamily.swift` (naam, bundle ID, repo, symbool, kleuren, een
  korte zin in het Engels en Nederlands; `soon: true` zolang er nog geen release is).
- Kopieer het bestand daarna ongewijzigd naar elke app, net als NuvikoLink.swift.
- Start het in de nieuwe app naast `NuvikoLink.start`: `NuvikoFamily.start(isOn: <niet in tests>, dutch: { <taal is nl> })`.
- Zet in de README de sectie **More apps / Meer apps** (kopieer die van een andere app).
