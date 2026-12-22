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

`isOn: false` in tests, zodat een test nooit de echte Nuviko antwoordt. Zo staat het nu in Velieko, Curviko, Widiko en
Ikooniko; gebruikers krijgen het met de volgende release van elke app.

## Een nieuwe functie toevoegen

1. Kies een naam voor de functie (zoals `wallpaper`) en een bericht (`io.github.catelixs.nuviko.wallpaper`).
2. Zet de naam in `features` in `Shared/NuvikoLink.swift`, met een handler zoals bij `style`. Verhoog `version` alleen als
   een bestaand bericht anders gaat werken.
3. Kopieer het bestand naar elke app die het kan, en voeg in `Links.swift` de kant van Nuviko toe.
4. Test met de Integraties-pagina in Nuviko (Developer Mode).
