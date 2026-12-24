# Nuviko: techniek en ontwikkeling

De centrale plek voor alle apps van de familie, voor macOS 13 en nieuwer. De gewone uitleg staat in de [README](../README.nl.md).

## Bouwen en testen

```sh
Scripts/build-app.sh        # maakt .build/Nuviko.app, voor iedereen; Xcode is niet nodig
Scripts/make-dmg.sh    # maakt dist/Nuviko.dmg
swift test             # installeert ook echt een test-app, in een eigen map
```

Omgevingsvariabelen, handig bij testen:

- `NUVIKO_HOME`: een andere map voor instellingen en de cache van GitHub. Dan haalt Nuviko ook de lijst niet van GitHub.
- `NUVIKO_APPLICATIONS` (debug): installeren en zoeken in deze map in plaats van Apps.
- `NUVIKO_GITHUB` (debug): antwoorden van GitHub uit een map, zoals `repos/catelixs/Curviko/releases/latest.json`.
- `NUVIKO_TAB` (debug): begin op deze pagina (`home`, `library`, `updates`, `look`, `settings`, en ontgrendeld `developer`, `inspector`, `logs`, `releases`).
- `NUVIKO_APP` (debug): open meteen de pagina van deze app (zoals `curviko`), of bekijk hem in de inspector.

## De apps

- `Catalog.swift` heeft de vijf apps ingebouwd, met kenmerken en schermafbeeldingen (alleen van `githubusercontent.com`).
  `catalog.json` in deze repository vult aan: nieuwe apps, andere teksten of
  `isHidden`. Een app op GitHub moet bij `catelixs/` horen en een bundle ID hebben dat begint met
  `io.github.catelixs.`. Van een ingebouwde app kan de lijst de naam, het bundle ID en de repository niet veranderen; wat de lijst weglaat, blijft zoals het is ingebouwd.
- Een release heeft een schijfkopie die precies `<naam>.dmg` heet, zoals de andere apps al doen. Zonder release toont Nuviko
  "Binnenkort".
- `Hub.locate` telt alleen kopieën in `/Applications` of `~/Applications`. Builds in projectmappen tellen niet mee.
- Plaatjes van apps die nog niet zijn geïnstalleerd staan in `Resources/Icons/<naam>.png` (256 px). Een nieuwe app kan in
  `catalog.json` een `iconURL` op `githubusercontent.com` krijgen.

## Installeren

`Installer` werkt zoals de updaters in de apps, maar voor elke app:

1. Download (zonder quarantainemarkering, dus geen waarschuwing van macOS) en vergelijk met de SHA-256 die GitHub gaf.
2. Koppel de schijfkopie alleen-lezen aan, en zoek de app met het juiste bundle ID.
3. Kopieer naar een map op dezelfde schijf, `codesign --verify --deep --strict`, en controleer het bundle ID nog eens.
4. Pas dan wordt de oude app in één stap vervangen. Een app die open was, gaat eerst netjes dicht en komt daarna terug met
   `--background`.

Nuviko werkt zichzelf bij met dezelfde code (`Updater.swift`).

## GitHub

Zonder account mag je GitHub 60 vragen per uur stellen. `GitHub.fetch` bewaart elk antwoord met zijn ETag; een antwoord dat
niet veranderde (304) telt niet mee. Eén keer zoeken is één vraag per app plus de lijst. Het overzicht stelt er twee per app.

## Eén app, Developer Mode met code

- Er is één Nuviko voor iedereen: Home, App-bibliotheek, Updates, App-stijl en Instellingen.
- Wie ontgrendeld is (zie Toegang), krijgt **Developer Mode**, aan en uit te zetten bij Instellingen. Dan komen er in de
  zijbalk Dashboard, App-inspector, Integraties, Logs en Releases bij. `AppInfo.isDeveloper` = ontgrendeld;
  `AppInfo.showsDeveloper` = dat plus Developer Mode.
- Gewone gebruikers zien onderaan Instellingen alleen een klein linkje **Ontwikkelaarstoegang…**. Pas als ze de
  aanvraagcode bekijken, wordt `access.json` geschreven.
- Vroeger was er een aparte Nuviko (`--dev`). Bij de eerste start neemt Nuviko eenmalig `downloads.json` en
  `links.json` uit `~/Library/Application Support/Nuviko` over, als het die zelf nog niet heeft.
- Developer Mode zet geen enkele controle uit: installeren gaat altijd met SHA-256, bundle ID en handtekening.

## Toegang tot Developer Mode

Nuviko gaat pas open met een ontgrendelcode. Geen vaste code (die staat in de open broncode), maar een handtekening:

- `swift Scripts/dev-key.swift` maakt één keer een sleutelpaar. De **geheime helft** staat in
  `~/Library/Application Support/Catelixs/Nuviko dev key` (alleen leesbaar voor jou, nooit in de projectmap). De
  **openbare helft** staat in `Resources/DevKey.pub`; `build-app.sh` zet die in de app.
- Op de Mac met de geheime sleutel is Nuviko vanzelf open. Daar kun je bij Instellingen > Developer **toegang geven**.
- Iemand anders ziet een **aanvraagcode** (`NVK-…`): een hash van zijn Mac plus een willekeurig getal. Plak die bij
  Toegang geven; de **ontgrendelcode** die eruit komt (Ed25519-handtekening) werkt alleen op die Mac. Met **Op slot**
  maakt hij een nieuwe aanvraagcode; de oude ontgrendelcode werkt dan niet meer.
- `swift Scripts/dev-key.swift --force` maakt een nieuwe sleutel. Alle gegeven ontgrendelcodes stoppen dan; de oude
  sleutel blijft ernaast bewaard.
- Eerlijk: de broncode is open, dus wie zelf bouwt kan dit slot eruit halen. Het slot houdt Developer Mode van de Nuviko die jij
  uitdeelt bij de mensen die jij kiest. Er zit niets geheims achter Developer Mode: alleen openbare GitHub-gegevens en
  wat er op de eigen Mac staat.
- Probeer het slot met `NUVIKO_KEY=/bestaat/niet` (alleen debug-builds).

## Herstelbestand

Instellingen > Developer > Herstelbestand. **Maken…** zet in één bestand (`.nuvikoherstel`): instellingen,
updategeschiedenis, getelde downloads, gekoppelde apps, de ontwikkelaarssleutel en het GitHub-token. Het zit op slot met
een eigen wachtwoord (PBKDF2-SHA256, 300.000 rondes, AES-GCM); zonder wachtwoord is het onleesbaar, ook voor ons.
**Terugzetten…** werkt ook als Nuviko nog op slot zit: sleutel en token gaan meteen terug, de bestanden bij de
volgende start (via `Restore/` in de supportmap), en Nuviko start opnieuw. Een andere sleutel die er al stond blijft
ernaast bewaard. Bewaar het bestand en het wachtwoord buiten deze Mac.

## Vangnet

- **Vorige versie**: voor elke update zet `Installer.keepPrevious` de app die er staat als zip in
  `Previous versions/<naam> <versie>.zip` (één per app, ook voor Nuviko zelf). Een zip, zodat macOS de oude nooit opent.
  `Installer.restorePrevious` zet hem terug na dezelfde controles als een download; de huidige wordt dan de bewaarde.
- **Oudere versie** uit de versiegeschiedenis: zelfde weg als een update, alleen met SHA-256 van GitHub (oude releases
  zonder vingerafdruk worden getoond maar niet geïnstalleerd).
- **Vast**: na teruggaan staat de app in `Preferences.held`; automatisch bijwerken en "Werk alles bij" slaan hem over.
- **Veilig starten** (`SafeStart`): stopte Nuviko twee keer achter elkaar onverwacht, dan start hij zonder zelf te zoeken
  en bij te werken. **Instellingen** hebben een reservekopie van de laatste goede start.

## Koppeling met de apps

Zie [KOPPELING.md](KOPPELING.md). Een nieuwe app toevoegen: [NIEUWE-APP.md](NIEUWE-APP.md).

## Developer Mode

- **Dashboard** (`DeveloperPage`): deze Mac, Nuviko zelf, en per app bundle ID, versie, build, handtekening, locatie en of hij
  draait. Onderaan de laatste waarschuwingen en fouten.
- **App-inspector** (`InspectorPage`): alles over één app, rechten (entitlements), crashrapporten, en **Controleer
  installatie** (`Diagnostics.validate`): dezelfde eisen als bij installeren, plus processor, macOS en quarantaine.
- **Logs** (`Log.swift`): zoeken en filteren op niveau, app, soort en periode; kopiëren, exporteren en wissen. Het log
  houdt de laatste 2000 regels bij in `log.json`, alleen op deze Mac. Debugregels alleen als dat aanstaat.
- **Integraties** (`IntegrationsPage`): per app de verbinding, functies, interfaceversie en laatste contact, met testen en
  herstellen.
- **Releases** (`OverviewPage`): GitHub en de projectenmap, zie hieronder. Daaronder de downloads: Nuviko schrijft
  elke dag de totalen op (`DownloadHistory`, `downloads.json`), per versie, en met een GitHub-token in de sleutelhanger
  (`GitHubToken`) ook bezoekers, kopieën en verwijzende websites van de laatste 14 dagen. Alleen totalen van GitHub;
  de gewone Nuviko stuurt nooit een token en telt niets.
- **Diagnoserapport** (`Diagnostics.report`): Mac, Nuviko, alle apps met controles, en de laatste 500 logregels.
- Paden in je thuismap worden in logs en rapporten `~`, en je accountnaam `<user>`, zodat je een rapport kunt delen.
- Lukt het bouwen niet meer na het wisselen, dan staat de dev-build los in `.build/dev`.

## Releases (alleen met ontwikkelaarstoegang)

<img src="images/overview-nl.png" width="720" alt="Het overzicht">


`Projects.scan` kijkt één map diep in de projectenmap naar `Scripts/build-app.sh` met het bundle ID van een app, en leest daar
de versie (`VERSION="…"` of `CFBundleShortVersionString`). Met git erbij ook: wijzigingen, commits die nog niet zijn gepusht
en de laatste commit. Er wordt niets veranderd.

## Venster

- Een zijbalk met de pagina's (`Tab` in `Hub.swift`). De bibliotheek opent de pagina van een app via
  `Navigation.detail`, de inspector kijkt naar `Navigation.inspected`.
- Gewone gebruikers zien geen technische details: een fout krijgt nette woorden in `Hub.failures`, de details gaan naar het log.
- `Look.swift`, `LookPage.swift`, `Controls.swift`, `Tour.swift` en een deel van `Updater.swift` komen uit Ikooniko en Widiko;
  houd ze zoveel mogelijk gelijk.
- `L("English")` geeft de tekst in de gekozen taal; de Engelse tekst is de sleutel in `Localization.swift`. Een test
  controleert of elke tekst een vertaling heeft, en of elke vertaling nog wordt gebruikt.

## Handtekening

- `build-app.sh` ondertekent met het certificaat "Catelixs Self-Signed" uit de sleutelhanger, als dat er is (hetzelfde voor
  alle apps van de familie). macOS herkent elke versie dan als dezelfde app en onthoudt toestemmingen na een update. De
  waarschuwing bij de eerste keer openen blijft: daarvoor is een Apple Developer-account nodig (`SIGN_IDENTITY`).
- Zonder het certificaat (op een andere Mac) werkt alles nog, ad hoc ondertekend.
- Altijd met hardened runtime (`--options runtime`): een ander programma kan geen eigen code in Nuviko laten meedraaien
  (`DYLD_INSERT_LIBRARIES`). Nuviko heeft geen extra rechten (entitlements) nodig.

## Een nieuwe versie

1. Verhoog `VERSION` en `BUILD` in `Scripts/build-app.sh`.
2. `swift test` en daarna `Scripts/make-dmg.sh`.
3. Maak op GitHub een release met een tag zoals `v0.1.0` en voeg `dist/Nuviko.dmg` toe. De naam moet precies zo blijven.
