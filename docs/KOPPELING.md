# Nuviko Link: hoe Nuviko en de apps samenwerken

Nuviko en de apps praten via meldingen van macOS (`DistributedNotificationCenter`), op dezelfde manier als Widiko en
Velieko dat al doen voor de klok.

## De berichten (versie 1)

| Bericht | Van → naar | `object` | `userInfo` |
|---|---|---|---|
| `io.github.catelixs.nuviko.hello` | Nuviko → iedereen | – | – |
| `io.github.catelixs.nuviko.here` | app → Nuviko | bundle ID van de app | `link`, `version`, `build`, `features`, `theme` |
| `io.github.catelixs.nuviko.style` | Nuviko → één app | bundle ID van die app | `theme`: naam van een van de negen thema's |

- Een app zegt `here` bij het opstarten, als Nuviko `hello` vraagt, en nadat hij een stijl heeft gekregen.
- `features` is een lijst met komma's. Nu: `status,style`. Nieuwe functies krijgen een eigen naam; Nuviko gebruikt alleen
  wat een app noemt, dus oude en nieuwe versies werken samen.
- Een app die dicht is, krijgt een stijl zodra hij `here` zegt (`Links.waiting`).

## Berichten tussen apps

Een app mag eigen berichten hebben, met zijn eigen naam ervoor. Hij noemt de functie in `features`
(`NuvikoLink.start(features: ["wallpaper"], …)`), zodat een andere app de knop alleen laat zien als die versie het kan.

| Bericht | Van → naar | `object` | `userInfo` | Functie |
|---|---|---|---|---|
| `io.github.catelixs.velieko.next` | Dockiko → Velieko | – | – | `wallpaper` |
| `io.github.catelixs.velieko.previous` | Dockiko → Velieko | – | – | `wallpaper` |
| `io.github.catelixs.velieko.pause` | Dockiko → Velieko | – | – | `wallpaper` |
| `io.github.catelixs.velieko.colours` | Velieko → iedereen | – | `colours`: tot 5 hexkleuren met komma's (`#1A2B3C,#…`) | `wallpaper` |
| `io.github.catelixs.ikooniko.open-app` | Dockiko → Ikooniko | bundle ID van een app | – | `open-app` |
| `io.github.catelixs.ikooniko.open-group` | Dockiko → Ikooniko | UUID van een groep in Dockiko | – | `open-group` |

- `next`, `previous` en `pause` zijn alleen opdrachten, zonder waarden: Velieko reageert hooguit één keer per seconde.
- Velieko stuurt `colours` als de achtergrond verandert (ook bij een video, met de kleuren van het beeld), nooit vaker dan
  één keer per seconde. Een app die de kleuren gebruikt, neemt alleen geldige hexkleuren aan en negeert de rest.
- `open-app` en `open-group` (Dockiko 0.2.0 en Ikooniko 0.3.0) kiezen alleen iets in het venster van Ikooniko; er verandert
  nooit een icoon door een bericht. Ikooniko zoekt de map van een groep zelf, het bericht bevat dus nooit een pad. Ongeldig of
  onbekend: er gebeurt niets.
- Zo vraagt Dockiko het: Ikooniko openen, `nuviko.hello` sturen, hooguit 10 seconden wachten op `here` met de functie in
  `features`, en dan één keer het bericht.
- Een app die wil weten wie er is, mag zelf `io.github.catelixs.nuviko.hello` sturen en luisteren naar `here`.

## Veiligheid

Elk programma op de Mac kan zo'n melding sturen. Daarom:

- Een app neemt alleen kleine, onschuldige waarden aan die hij zelf controleert, zoals de naam van een eigen thema. Nooit
  paden, links of opdrachten.
- Nuviko neemt alleen antwoorden aan van bundle ID's uit de catalogus, en knipt elke waarde kort af.
- Een app reageert op `style` alleen als het `object` zijn eigen bundle ID is.

## In een app

`Shared/NuvikoLink.swift` is in elke app hetzelfde: kopieer het ongewijzigd. In `applicationDidFinishLaunching`:

```swift
NuvikoLink.start(isOn: !AppInfo.isTest, theme: { AppSettings.shared.values.uiTheme.rawValue }) { name in
    guard let theme = UITheme(rawValue: name) else { return false }
    AppSettings.shared.change { $0.uiTheme = theme; $0.uiLook.followTheme() }
    return true
}
```

`isOn: false` in tests, zodat een test nooit de echte Nuviko antwoordt. Zo staat het in elke app van de familie.

## Een nieuwe functie toevoegen

1. Kies een naam voor de functie (zoals `wallpaper`) en een bericht (`io.github.catelixs.nuviko.wallpaper`).
2. Een functie van één app: geef de naam mee via `NuvikoLink.start(features: […])` en luister zelf naar het eigen bericht.
   Een functie voor alle apps: zet hem in `Shared/NuvikoLink.swift`, met een handler zoals bij `style`. Verhoog `version`
   alleen als een bestaand bericht anders gaat werken.
3. Kopieer het bestand naar elke app die het kan, en voeg in `Links.swift` de kant van Nuviko toe.
4. Test met de Integraties-pagina in Nuviko (Developer Mode).
