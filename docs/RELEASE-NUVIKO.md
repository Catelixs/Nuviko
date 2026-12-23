# De eerste release van Nuviko

**Uitgebracht op 22 december 2026: Nuviko 0.1.0** (github.com/Catelixs/Nuviko). Tegelijk: Curviko 1.4.1, Velieko 1.4.0 en
Widiko 0.1.2. Echte proef gedaan met Velieko (installeren 1.3.3, bijwerken, terugzetten, verwijderen, en bijwerken naar
de nieuwe 1.4.0). Nuviko 0.1.1 (voortgangsbalk in je eigen stijl) uitgebracht op 22 december 2026; Nuviko 0.1.0 werkte zichzelf daarbij
echt bij naar 0.1.1 (gedownload, gecontroleerd, 0.1.0 bewaard als vorige versie). Nuviko 0.1.2 (nieuw icoon: een berg van
apps met Nuviko en zijn golf bovenop; geen ster meer) uitgebracht op 22 december 2026. Nuviko 0.1.3: nieuw plaatje
voor Ikooniko (sticker in plaats van sterretje) en een stapel-symbool in de menubalk en de rondleiding. Nuviko 0.1.4: blok Groei in Developer Mode (downloads per week,
bezoekers en bron, bezoekers die downloaden, nieuwste versie), per app en voor alle apps; alleen totalen van GitHub. Nuviko 0.1.5: label "Werkversie" voor eigen builds
buiten Programma's (Developer Mode; Nuviko blijft eraf), tijdens een GitHub-pauze het laatst bekende antwoord (ook "Binnenkort"),
en een melding "Je bent offline" (gedeeld bestand `Shared/NuvikoOffline.swift`, voor alle apps); installeren wacht tot je online bent. Nuviko 0.1.6: Nuviko zelf op de pagina Updates (en "Nu zoeken" kijkt ook naar Nuviko),
"Vraag alle apps" zegt wie antwoordde, en eigen downloads tellen niet mee (knop bij Releases; installaties via Nuviko vanzelf).
Nuviko 0.2.0 (23 december 2026, eerste release volgens het nieuwe ritme): Nuviko als eigen kaart in de App-bibliotheek, en de
fixes uit de eerste stresstest (hooguit één GitHub-vraag per 30 seconden per knop, rustiger opslaan van instellingen, geen
stortvloed aan Link-berichten).
Nuviko 0.2.1 (23 december 2026, bug patch uit de testpanels): geen tweede download van een versie die er al staat, Curviko-plaatjes
in het Nederlands (en voortaan het Engelse plaatje als terugval), teksten zonder getallen die verouderen, geen groen vinkje op een lege Mac.

## Wacht op de volgende versie
Niet meteen uitbrengen: verzamelen, en pas online als de eigenaar het zegt (na `/bughunt` en `/stresstest`).
Bug patch = alleen belangrijke fixes (0.2.x); release = nieuwe of betere dingen, fixes gaan mee (0.3.0).

**Fixes**
- (nog niets)

**Nieuw**
- Terugzetten na een update kan nu ook met één klik vanuit de geschiedenis op de pagina Updates ("Zet 1.5.1 terug…"),
  naast de bestaande knop op de pagina van de app. Zonder internet, instellingen blijven.
- Developer Mode, Releases: "Terug naar een oudere versie" telt per app de downloads van een oudere versie terwijl er al
  een nieuwere was (alleen GitHub-totalen per versie, vanaf nu; terugzetten zonder download telt niet).

Nog open: de melding "Achtergrondonderdelen toegevoegd" van macOS komt na elke update terug, omdat de apps ad-hoc
ondertekend zijn. Idee: één eigen (zelf gemaakt) ondertekeningscertificaat voor alle apps, eerst testen.

Stand op 22 december 2026. Volgorde = de volgorde waarin we het doen.

## Al klaar
- Gebruikersdeel: Home, App-bibliotheek (zoeken, filters, detailpagina's), Updates, App-stijl, Instellingen, rondleiding.
- Veilig installeren: SHA-256 van GitHub, handtekening, bundle ID; vorige versie bewaard en terug te zetten; veilige start.
- Koppeling met de apps (één stijl voor alle apps), Developer Mode met ontgrendelcode, herstelbestand.
- Engels en Nederlands (test bewaakt elke tekst), 25 tests, DMG met uitleg.

## 1. Alles werkt (bugjacht en echte proef)
Bugjacht ronde 1 gedaan op 22 december 2026: downloads hebben nu een maximale grootte, versienamen in bestandsnamen worden
opgeschoond, herstelbestanden hebben een maximale grootte. Nog te doen: de echte proef hieronder.
- Grote bugjacht volgens PLAN-EEN-APP.md (installer, catalogus, koppeling, herstelbestand, toegang, logs, geheugen).
- Echte proef met echte apps: installeren, bijwerken, terugzetten, verwijderen (Velieko, Curviko, Widiko).
- Nuviko zichzelf laten bijwerken (een 0.1.1 na 0.1.0).
- Zonder internet, met GitHub-limiet, bij de eerste start, in licht en donker.

## 2. Goed te vinden
- Repo `catelixs/Nuviko` op GitHub (git init, eerste commit, push: alleen met akkoord).
- `catalog.json` staat dan op `main`; Nuviko haalt de lijst daar vandaan.
- README met downloadknop en schermafbeeldingen (EN + NL), zoals de andere apps.
- Release-workflow of script: DMG bouwen, uploaden, digest controleren.
- In de andere apps `soon: true` weghalen bij Nuviko (NuvikoFamily.swift) en de links in de README's terugzetten.

## 3. Mooi
- Alle pagina's langs in licht, donker en elk thema; afstanden, uitlijning, lege toestanden, foutmeldingen.
- Icoon en DMG-achtergrond nog één keer bekijken.

## 4. Makkelijk aan te passen — gebouwd op 22 december 2026
Nu al: thema's, licht/donker, verrassing, kleuren (knoppen, thema, achtergrond), hoeken, panelen, plaatjes, letters,
effect, namen onder plaatjes, en "deze stijl in al je apps".
Erbij gekomen:
- Instellingen > Algemeen: **Opent met** (startpagina) en **Menubalk** (icoon met aantal, alleen icoon, geen icoon).
- App-bibliotheek: knop voor **grote of compacte kaarten**, en **Ordenen**: slepen voor je eigen volgorde, oogje om te
  verbergen (verborgen apps krijgen nog wel updates). Geldt ook voor Home.
- App-stijl > **Jouw stijlen**: bewaren (max. 30), gebruiken, delen als `.nuvikostyle`-bestand, openen. Een gedeeld
  bestand wordt gecontroleerd: alleen bekende waarden, kleuren alleen als #RRGGBB, korte naam, kleiner dan 64 KB.
Nog als idee: meldingen per app, tijdstip van automatisch bijwerken.

## 5. Uitbrengen
- Versie 0.1.0, DMG maken, laatste bugjacht (afspraak: voor elke release), dan pas online.
