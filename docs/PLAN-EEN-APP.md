# Plan: één Nuviko-app, Developer Mode met code

Status: gebouwd op 22 december 2026. De bugjacht hieronder is de volgende stap. Lees ook docs/ONTWIKKELING.md (Toegang, Herstelbestand).

## Idee

Er is nog maar één app: Nuviko. Iedereen krijgt dezelfde app. Developer Mode zit erin, maar gaat alleen open met een
ontgrendelcode van de maker (de handtekening uit `DevAccess.swift`, die bestaat al). De aparte build `--dev`
("Nuviko Dev", eigen bundle ID en eigen map) verdwijnt.

## Stappen

1. `#if DEV` en `AppInfo.isDev` weghalen. `AppInfo.showsDeveloper` wordt `DevAccess.shared.isUnlocked && developerMode`.
   `GitHubToken`, `Recovery` en de Authorization-header kijken dan ook naar `isUnlocked` in plaats van naar `isDev`.
2. `DevKey.pub` gaat in elke build mee (`build-app.sh`), niet alleen in `--dev`.
3. Instellingen: een rustige regel "Ontwikkelaar" onderaan met de aanvraagcode, of verstopt achter Option-klik op de
   versie, zodat gewone gebruikers er niet over struikelen.
4. Overstappen: bij de eerste start de gegevens uit `~/Library/Application Support/Nuviko Dev` (downloads.json,
   links.json, history) samenvoegen met die van Nuviko, of dat via het herstelbestand laten doen. Daarna Nuviko Dev weg.
5. Automatisch bijwerken: de regel "Dev slaat over als Nuviko draait" vervalt. Nuviko werkt zichzelf weer gewoon bij,
   ook voor de maker.
6. Tests aanpassen (`peopleOnlySeeTheirOwnPages`: op slot = geen dev-pagina's), docs en README bijwerken.

## Veiligheid: eerlijk beeld

- **De code raden of vinden kan niet.** De app heeft alleen de openbare sleutel. Een ontgrendelcode is een
  Ed25519-handtekening op een code van één Mac. Zonder de geheime sleutel valt er niets na te maken.
- **Het slot eruit halen kan wel.** De broncode is open: wie zelf bouwt of de app aanpast, kan Developer Mode openen.
  Dat is bij elke open-source app zo. Daarom mag Developer Mode **niets geheims** bevatten en **niets gevaarlijks kunnen**:
  - alleen openbare GitHub-gegevens en wat er al op de eigen Mac staat;
  - het GitHub-token is van wie het zelf invult, en staat in de eigen sleutelhanger;
  - Developer Mode zet nooit een controle uit (SHA-256, bundle ID en handtekening blijven altijd aan).
  - Zo levert een "gehackte" Developer Mode niemand iets op.
- **Het echte gevaar zit in de updates.** Wie de GitHub-releases van catelixs kan aanpassen, kan apps vervangen.
  Beschermen: 2FA op GitHub, een sterke wachtwoordmanager, eigen tokens alleen met leesrechten, en later een
  Developer ID-handtekening plus notarisatie (dan controleert Nuviko ook de Team ID, niet alleen de bundle ID).

## Grote bugjacht + veiligheidscheck (volgende sessie)

Hele app nalopen, en vooral deze punten:

- Installer: kan een DMG met een symlink of een vreemde app-naam buiten /Applications schrijven? Wordt een
  half-gedownloade update altijd netjes teruggedraaid?
- Catalogus van GitHub: alleen apps van de familie, alleen https, geen andere repo (er zijn al tests, nog eens nalopen).
- Nuviko Link: is elke waarde uit een melding van een andere app gecontroleerd? Kan een vreemd programma met hetzelfde
  bundle ID iets laten doen dat schade geeft? (Nu alleen een thema, dat is onschuldig.)
- Herstelbestand: bestandsnamen alleen uit de vaste lijst (getest); een groot of kapot bestand mag niet laten crashen.
- DevAccess: gedrag bij een kapotte access.json, en bij een andere Mac (gekloonde schijf: andere hardware-ID).
- Logs en het diagnoserapport: nooit een token, sleutel of volledig pad.
- Geheugen en timers: vaker scannen dan nodig, geen lekken bij lang draaien in de menubalk.
- Taal: alle nieuwe teksten vertaald (de test bewaakt dit).

Werkwijze: eerst rapporteren wat er gevonden is, dan veilig fixen, dan `swift test`, beide builds, en apps naar de
Nuviko-map.
