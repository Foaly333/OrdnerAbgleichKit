# Changelog

Solange das Paket `0.x` ist, heißt ein neuer **Minor**-Stand „Schnittstelle geändert“,
ein **Patch** „nur Fehlerbehebung“.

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
