# Testpanel 23 december 2026: Emma, Milan en Noah

Eerste testpanel. Een volgende ronde vergelijkt hiermee (regel 20).

## Hoe er getest is (eerlijk)
- **Echt uitgevoerd** met Nuviko 0.2.0 (debug-build, eigen testmap voor gegevens en Programma's, zodat je eigen Mac niet veranderde):
  eerste start, rondleiding, alle pagina's (ook Developer Mode), een echte installatie en verwijdering van Curviko 1.5.1 van GitHub,
  offline (`NUVIKO_OFFLINE=1`), kapotte bestanden, metingen van CPU, geheugen en lekken.
  Bewijs: 25 screenshots in de tijdelijke map van de sessie, het logboek van Nuviko, `ps`, `top` en `leaks`.
- **Gemeten maar niet bediend:** Velieko 1.5.0, Curviko 1.5.1, Widiko 0.1.2 en Ikooniko 0.1.0, zoals ze op deze Mac draaiden.
  Klikken in die apps kan het panel niet (geen bediening van andere apps), dus hun functies zijn **niet getest**.
- **De meningen van Emma, Milan en Noah zijn een simulatie**, gebaseerd op wat echt gezien en gemeten is. Niets is verzonnen.
- De 3 echte downloads van Curviko staan in `own-downloads.json` en tellen dus niet mee.

| App | Versie | Status | Wat er getest is |
|---|---|---|---|
| Nuviko | 0.2.0 (8) | Getest | Alles hierboven |
| Velieko | 1.5.0 | Gedeeltelijk | Detailpagina, Link-antwoord, geheugen/CPU/lekken, bureaublad-screenshot |
| Curviko | 1.5.1 | Gedeeltelijk | Echte installatie + verwijdering via Nuviko, metingen |
| Widiko | 0.1.2 | Gedeeltelijk | Detailpagina, metingen |
| Ikooniko | 0.1.0 | Gedeeltelijk | Niet uitgebracht ("Binnenkort"); venster bekeken, metingen |
| Dockiko | – | Niet beschikbaar | "Binnenkort", alleen een idee |

## Metingen (stil op de achtergrond, Energiebesparing aan)
| App | CPU | Geheugen | Threads | Lekken |
|---|---|---|---|---|
| Nuviko 0.2.0 | 0,0 % | 91 MB | 6 | 0 |
| Velieko 1.5.0 | 0,0 % | 93 MB | 10 | 0 |
| Curviko 1.5.1 | 0,0 % | 79 MB | 4 | 0 |
| Widiko 0.1.2 | 0,0 % | 57 MB | 3 | 0 |
| Ikooniko 0.1.0 | 0,0 % | 102 MB | 4 | 0 |

Curviko installeren via Nuviko: **4 seconden**, digest gecontroleerd, ad-hoc ondertekend, geen quarantaine-melding.

## Gevonden problemen
| ID | App | Wie | Prioriteit | Probleem | Status |
|---|---|---|---|---|---|
| N-01 | Nuviko | Noah | Belangrijk | Nog een keer "installeren" terwijl dezelfde versie er al staat, downloadt hem opnieuw. Hij wordt dan als zijn eigen "vorige versie" bewaard; in de geschiedenis staat "Curviko 1.5.1 → 1.5.1", en er komt een extra download bij. Na te doen: installeer een app en stuur daarna nog een installatie (menubalk, of een dubbele opdracht). | ✅ Opgelost: zelfde versie = niets doen. Live bewezen (3× opnieuw: geen download). |
| N-02 | Nuviko | Emma | Klein | Op een lege Mac staat bij "Kies een app om te beginnen" een groen vinkje, alsof alles al klaar is. | ✅ Opgelost: icoon van de bibliotheek in de accentkleur. |
| N-03 | Nuviko | Noah | Klein | Integraties: een app die net antwoordde, staat als "Niet geïnstalleerd" (grijs) als hij buiten Programma's draait. Dat lijkt tegenstrijdig. | Open. Voorstel: "Open, maar niet in Programma's". |
| N-04 | Nuviko | Noah | Klein | Een kapot `settings.json` geeft stil de standaardinstellingen, zonder melding. Niet gecrasht (goed), maar je merkt het niet. | Open. Voorstel: eenmalige melding en een kopie van het kapotte bestand. |
| V-01 | Velieko | Noah | Klein | De download is 134 MB (gisteren 1.4.1: 86 MB, +56 %). | Voor de Velieko-chat: nagaan wat er groter werd. |
| V-02 | Velieko | Emma | Klein | De pixel-klok op het bureaublad leest als "14:79" (de 2 lijkt op een 7). | Voor de Velieko-chat: niet zeker, controleren. |
| I-01 | Ikooniko | Emma | Klein | 14 wijzigingen staan "nog niet op je Mac". Dat is duidelijk gemeld, maar er staan twee knoppen naast elkaar ("Toepassen" en "Alles toepassen (14)"). | Voor de Ikooniko-chat. |

## Emma (24, beginner)
**Geteste app:** Nuviko 0.2.0. **Status:** getest.
**Eerste indruk:** "Ik snap meteen wat het is: alle apps op één plek. De rondleiding is kort, en 'Overslaan' staat er gewoon."
**Positief:** geen account; grote kaarten met een duidelijke knop "Installeren"; installeren duurde maar een paar seconden;
offline staat er gewoon "Je bent offline" met uitleg, geen foutmelding; verwijderen houdt je instellingen.
**Negatief:** het groene vinkje op een lege Mac (N-02); "Binnenkort" bij twee apps, zonder te zeggen wanneer;
in Instellingen staat een heel lang pad bij "Nieuwe apps komen in".
**Cijfers:** gebruiksgemak 8 (alles vond ik zonder uitleg) · vormgeving 8 · functionaliteit 7 (installeren werkt, maar 2 van 5 apps zijn er nog niet) · betrouwbaarheid 8 · ervaring 8.
**Eindoordeel:** "Dit kan ik zelf. Ik zou het aan een vriendin geven."

## Milan (29, creatieve poweruser)
**Geteste app:** Nuviko 0.2.0 (App-stijl, bibliotheek). **Status:** getest. De andere apps: functies niet getest.
**Eerste indruk:** "App-stijl is verrassend uitgebreid voor een hub."
**Positief:** 9 thema's plus Systeem/Licht/Donker; eigen knopkleur, achtergrond (thema, kleur of wallpaper), hoeken, panelen,
plaatjes, letters, effect; "Verras me"; een stijl opslaan als bestand en delen; de stijl gaat via Nuviko Link naar de andere apps;
compacte of grote kaarten en een eigen volgorde.
**Negatief:** geen live voorbeeld van hoe een stijl in de andere apps eruitziet; geen lijst van opgeslagen stijlen in de app
(alleen bestanden); de kaarten tonen geen screenshots, die staan pas op de detailpagina.
**Ontbreekt:** meerdere monitoren konden niet getest worden; delen werkt alleen via een bestand.
**Cijfers:** gebruiksgemak 8 · vormgeving 9 (consistente familie-look, dezelfde iconenstijl) · functionaliteit 7 · betrouwbaarheid niet getest door Milan · ervaring 8.
**Eindoordeel:** "Mooi en consistent. Ik wil nu de apps zelf kunnen proberen."

## Noah (35, ontwikkelaar)
**Geteste app:** Nuviko 0.2.0 met Developer Mode, plus metingen van alle apps. **Status:** getest (Nuviko), gemeten (de rest).
**Positief:** elke download wordt tegen de SHA-256 van GitHub gecontroleerd; 0 lekken in alle 5 apps; 0 % CPU stil; kapotte bestanden
laten de app niet crashen; het logboek maskeert je gebruikersnaam (`<user>`); dashboard met macOS, model, geheugen, Energiebesparing
en per app bundle-ID, versie, handtekening, locatie en of hij draait; "Vraag alle apps" kreeg antwoord van Velieko, Curviko en Widiko.
**Negatief:** N-01 (opgelost); kapotte instellingen worden stil gereset (N-04); ad-hoc ondertekening, dus de eerste keer openen
geeft een melding van macOS en na elke update "Achtergrondonderdelen toegevoegd".
**Niet getest:** geweigerde toestemmingen, een volle schijf, slaapstand tijdens een download, meerdere monitoren,
CPU van Velieko terwijl een video speelt zonder Energiebesparing.
**Cijfers:** gebruiksgemak 8 · vormgeving 8 · functionaliteit 8 · betrouwbaarheid 8 (na de fix van N-01) · ervaring 8.
**Eindoordeel:** "Technisch netjes en zuinig. De ondertekening is de grootste drempel voor een publieke release."

## Verschillen tussen het panel
- **Developer Mode:** Emma ziet het nooit (goed). Noah vindt het juist de sterkste kant.
- **App-stijl:** Milan wil nog meer (live voorbeeld in de andere apps). Emma vindt het al genoeg en gebruikt vooral "Verras me".
- **"Binnenkort":** Emma wil weten wanneer. Noah vindt het eerlijk dat niets belooft wat er nog niet is.

## Prioriteiten
- **Direct (gedaan):** N-01, N-02.
- **Voor een publieke release:** een eigen ondertekening, zodat de meldingen van macOS wegblijven (staat al op de lijst);
  N-04 (melding bij kapotte instellingen); V-01 nagaan.
- **Later:** N-03; live voorbeeld van een stijl; een verwachte datum bij "Binnenkort"; meerdere monitoren testen.

## Klaar voor uitbrengen?
| App | Status | Waarom |
|---|---|---|
| Nuviko | **Klaar voor beperkte bètatests** | Alles getest, met bewijs. De ad-hoc ondertekening houdt een publieke release tegen. |
| Velieko | Klaar voor interne tests | Alleen gemeten, functies niet bediend: te weinig bewijs voor meer. |
| Curviko | Klaar voor interne tests | Installeren via Nuviko werkt echt; de functies zelf niet bediend. |
| Widiko | Klaar voor interne tests | Alleen gemeten. Veel werk staat nog niet in git. |
| Ikooniko | Klaar voor interne tests | Niet uitgebracht. Het toepassen van iconen verandert je Mac, dus dat is niet getest. |
| Dockiko | Niet klaar voor testen | Bestaat nog niet. |

## Conclusie
**Sterk:** één consistente familie, eerlijk over privacy, zuinig, en vriendelijk bij offline en fouten.
**Zwak:** de ondertekening, twee apps die nog niet bestaan, en de apps zelf zijn nog niet echt bediend.
**Volgende testronde:** laat elke app-chat zijn eigen app bedienen met zijn eigen testhooks (Emma, Milan, Noah per app).
