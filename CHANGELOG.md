# Changelog

Solange das Paket `0.x` ist, heißt ein neuer **Minor**-Stand „Schnittstelle geändert“,
ein **Patch** „nur Fehlerbehebung“.

## 0.2.0 — 2026-12-21

Vorschau-UI (Vorhaben `docs/vorhaben/2026-12-kit-kern.md`, K6). Einbetten:
`docs/referenz/ordner-abgleich.md`, §4 „Vorschau-UI einbetten“.

### Neu — `OrdnerAbgleichViewKit`

- **`OrdnerAbgleichAnsicht`** — fertige Einstiegsansicht: Ordner wählen/wechseln/vergessen
  (`.fileImporter`, Bookmark über `OrdnerZugriffProtocol`), Stand, „Abgleichen…“ mit Vorschau,
  „In Ordner schreiben“, „Neu beginnen…“, Fortschritt, Fehler, Ergebnis des letzten Laufs.
  Initialisierer `init(domaene:zugriff:standStore:erklaerung:)`,
  `init(domaene:festerOrdner:standStore:erklaerung:)` (ohne Dateiauswahl, für die Prüfung im
  Simulator) und `init(viewModel:erklaerung:)`.
- **`OrdnerAbgleichViewModel`** (`@Observable`) mit denselben Initialisierern sowie
  `init(domaene:ablage:standStore:)`; öffentlich außerdem `statusZeile`, `laeuft`,
  `aktualisiere()`.
- Intern: Vorschau mit Gruppen je Einordnung, Abwahl je Zeile und Gruppe, Entscheidung je
  Konflikt- und Löschzeile, Sammelentscheidungen, Bestätigung vor Unwiderruflichem, zweite
  Bestätigung bei der Massenlösch-Warnung, Neubeginn-Hinweis, Detail mit Feld-Differenz und
  Textvergleich, „Plan veraltet“ mit Neuberechnen; `accessibilityIdentifier` an allen
  Bedienelementen (Liste in der Referenz).

### Tests

- Die Testdomäne liegt jetzt im Hilfstarget `OrdnerAbgleichTestHilfen` (kein Produkt) und
  dient den Tests von CoreKit und ViewKit; neues Testtarget `OrdnerAbgleichViewKitTests`.

## 0.1.0 — 2026-12-21

Erster Stand: der Ordner-Abgleich des MaterialOrganizers, verallgemeinert
(Vorhaben `docs/vorhaben/2026-12-kit-kern.md`, K1–K5, K7). Regeln und Anleitung:
`docs/referenz/ordner-abgleich.md`.

### Neu — `OrdnerAbgleichCoreKit`

- **Andockstelle** `OrdnerAbgleichDomaene` (Abbild, Leser, Kanon, Verweise, innere Kennungen,
  Differenz, Einlesen in einer Transaktion, Darstellung je Art) mit `OrdnerAbbild`,
  `OrdnerLesung`, `OrdnerEinleseAuftrag`, `OrdnerEinleseBericht`, `OrdnerAbgleichKonfiguration`.
- **Engine** `OrdnerAbgleichEngine`: `plane(in:)`, `wendeAn(plan:auswahl:entscheidungen:in:)`,
  `schreibe(in:)`, `standStatus(fuer:)`, `verwirfStand(fuer:)`; Fortschritt
  (`OrdnerFortschritt`), Ergebnisse (`OrdnerSchreibErgebnis`, `OrdnerAnwendeErgebnis`,
  `OrdnerEinleseErgebnis`), Fehler `OrdnerAbgleichFehler` mit deutschen Meldungen.
- **Offene Typen:** `OrdnerArt` (String), `OrdnerKennung` (UUID, Datum, Pfad …),
  `OrdnerObjekt<Dokument>` mit Elternkennung und beliebig vielen Dateien; mehrere Objekte je
  Datei.
- **Einordnung und Plan:** `OrdnerEinordner.entscheide` (Dreiwegevergleich), `OrdnerAbgleichPlan`,
  `OrdnerPlanZeile`, `OrdnerEinordnung`, `OrdnerDifferenz`, `OrdnerEntscheidung(en)`,
  `OrdnerNeubeginn`.
- **Stand:** `OrdnerAbgleichStand`, `OrdnerStandEintrag`, `OrdnerAbgleichStandStore`
  (Application Support, je Ordner, `formatVersion`).
- **Kanon und Signatur:** `OrdnerKanon`, `OrdnerKanonUmfang`, `OrdnerSignaturPaar`.
- **Ablagen:** `OrdnerAblage` mit `OrdnerDateisystemAblage` (koordiniert) und
  `OrdnerSpeicherAblage`; träge Inhalte `OrdnerDateiInhalt`, `OrdnerHash`, `OrdnerLeseRegeln`.
- **Zugriff:** `OrdnerZugriff` (Bookmark, Security Scope unter macOS),
  `OrdnerBookmarkAblageProtocol`, `UserDefaultsBookmarkAblage`.
- **Format:** `OrdnerNamen`, `OrdnerNamenVergabe`, `OrdnerPfad`, `OrdnerYAML`, `OrdnerVerweis`,
  `OrdnerSchema`.

### `OrdnerAbgleichViewKit`

- Nur Gerüst; die Vorschau-UI folgt mit K6.
