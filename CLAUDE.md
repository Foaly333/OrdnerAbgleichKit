# OrdnerAbgleichKit — Arbeitsrichtlinie

Für Orchestrierung, Bauen, Simulator und Vorhaben gilt `~/App-Projekte/CLAUDE.md`. Für Swift und
SwiftUI gilt die Programmierrichtlinie der App-Projekte (`~/App-Projekte/LifeOS/CLAUDE.md`) mit
den folgenden Abweichungen und Zusätzen.

## Abweichungen

- **Bezeichner sind deutsch** (wie KIKit): `OrdnerAbgleichEngine`, `wendeAn`, `Papierkorb`.
- **Plattform ist 27:** `.iOS(.v27)`, `.macOS(.v27)`.
- **Kein SwiftData.** Den Bestand kennt nur die App; das Kit sieht ihn über die Andockstelle
  `OrdnerAbgleichDomaene` als Dateien und Objekte.

## Zusätze

- **Das Paket kennt keine App.** Kein App-Name, kein Modelltyp einer App im Code. Was eine App
  beisteuern muss, ist Teil der Andockstelle.
- **Öffentlich ist eine Entscheidung.** `public` nur, was eine App braucht; jedes öffentliche
  Symbol hat einen DocComment. Jede Schnittstellenänderung steht in `CHANGELOG.md` und hebt den
  Minor-Stand, solange das Paket `0.x` ist.
- **Sicherheitsverhalten wird nicht vereinfacht** (Vorhaben `2026-12-kit-kern`, E5): ohne
  Entscheidung unangetastet, im Ordner nie endgültig löschen, Hash vor Überschreiben und
  Entfernen, Massenlösch-Schutz, Neubeginn, „Plan veraltet“. Die Regeln stehen in
  `docs/referenz/ordner-abgleich.md` und werden von dort verlinkt, nicht kopiert.
- **Tests brauchen keine App:** Die Testdomäne im Hilfstarget `OrdnerAbgleichTestHilfen` (Mappen, Notizen, Schlagworte)
  prüft jeden Rundlauf gegen einen temporären Ordner **und** die Speicher-Ablage.

## Bauen und Prüfen

- Schemes: `OrdnerAbgleichKit-Package` (alles), `OrdnerAbgleichCoreKit`, `OrdnerAbgleichViewKit`.
- Tests (macOS, kein Simulator):
  `~/.claude/bin/xcb -scheme OrdnerAbgleichKit-Package -destination 'platform=macOS' test`
- iOS-Build: `~/.claude/bin/xcb -scheme OrdnerAbgleichKit-Package -destination 'generic/platform=iOS Simulator' build`
- Sichtprüfungen gibt es im Paket nicht; die Vorschau-UI wird in der abnehmenden App geprüft.

## Dokumentation

`docs/referenz/` dauerhaft Gültiges, `docs/vorhaben/` laufende Arbeitspakete, Register
`docs/README.md`. Format und Log nach dem Muster von KIKit.
