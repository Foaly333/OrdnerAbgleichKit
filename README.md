# OrdnerAbgleichKit

Abgleich eines App-Bestands mit einem frei gewählten Ordner. Die App spiegelt einen Teilbestand
als Dateibaum (YAML, Text, Binärdaten) in einen Ordner; ein externer Autor — Mensch oder KI —
liest und ändert ihn; die App gleicht per Knopf mit Vorschau ab, in beide Richtungen, mit
Dreiwegevergleich über einen gemerkten Stand.

- **Regeln und Anleitung „So dockt eine App an“:** [docs/referenz/ordner-abgleich.md](docs/referenz/ordner-abgleich.md)
- **Herkunft:** verallgemeinert aus dem Ordner-Abgleich des MaterialOrganizers
- **Plattform:** iOS 27 / macOS 27, Default Isolation `MainActor`, Bezeichner deutsch

## Produkte

| Produkt | Inhalt |
|---|---|
| `OrdnerAbgleichCoreKit` | Andockstelle `OrdnerAbgleichDomaene`, `OrdnerAbgleichEngine`, Einordnung, Plan, Entscheidungen, Stand, Kanon und Signaturen, Ablagen (Ordner, Speicher), Zugriff (Bookmark), Namen, YAML — **ohne SwiftUI** |
| `OrdnerAbgleichViewKit` | Vorschau-UI (in Arbeit, K6) |

## Kurz

```swift
let engine = OrdnerAbgleichEngine(domaene: meineDomaene)
let ordner = try OrdnerZugriff().loeseOrdnerAuf()          // Bookmark
let plan = try await engine.plane(in: ordner.ablage)        // Vorschau
let ergebnis = try await engine.wendeAn(plan: plan, auswahl: plan.standardAuswahl,
                                        entscheidungen: entscheidungen, in: ordner.ablage)
```

Die App schreibt eine Klasse, die `OrdnerAbgleichDomaene` erfüllt — alles Weitere in der Referenz.
