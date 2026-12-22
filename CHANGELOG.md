# Changelog

Solange das Paket `0.x` ist, heißt ein neuer **Minor**-Stand „Schnittstelle geändert“,
ein **Patch** „nur Fehlerbehebung“.

## 0.4.0 — 2026-12-22

K13 (Vorhaben `docs/vorhaben/2026-12-kit-kern.md`): Befunde der dritten Sichtprüfung im
Daily-Tracker — nichts wird still übersprungen, weiche Verweise, außen fehlende Dateien. Rein
additiv; bestehende Signaturen unverändert.

### Neu — `OrdnerAbgleichCoreKit`

- **Weiche Verweise (R9):** `OrdnerVerweisAngabe.weich: Bool` (neuer letzter Parameter
  `weich:` im Initialisierer, Standard `false` = hart). Ein weicher Verweis auf ein Ziel, das im
  selben Lauf gelöscht wird oder nirgends existiert, hält das verweisende Objekt nicht auf; die
  Domäne geht in `wendeAn` selbst damit um. Auf eine falsche Art, ein abgelehntes oder ein nicht
  ausgewähltes neues Ziel wirkt er weiter hart.
- **Abhängigkeiten im Plan (R17):** `OrdnerPlanZeile.haengtAn: [OrdnerAbhaengigkeit]`
  (`ziel`, `stelle`, `bedingung`: `.wirdGeloescht` | `.wirdEingelesen`) und
  `OrdnerAbgleichPlan.nichtUebernommen(auswahl:entscheidungen:) -> [OrdnerKennung:
  OrdnerNichtUebernommen]` (`kennung`, `wegen`, `grund`) sowie
  `OrdnerAbgleichPlan.einzulesen(auswahl:entscheidungen:)`: welche Zeilen bei den aktuell
  gewählten Entscheidungen nicht übernommen würden, mit demselben Grund, den das Ergebnis
  unter „Übersprungen“ nennt.
- **Fehlende Dateien (R14):** `OrdnerHinausArt.wiederherstellen` und
  `OrdnerPlanZeile.wiederherzustellen: [String]` — fehlt im Ordner eine Datei, die die App laut
  Stand für ein sonst unverändertes Objekt geschrieben hat, schreibt „In Ordner schreiben“ bzw.
  der Abgleich sie zurück, statt das Objekt abzulehnen.

### Neu — `OrdnerAbgleichViewKit`

- Zeilen, die bei den gewählten Entscheidungen nicht übernommen würden, tragen den Hinweis
  „Wird nicht übernommen, solange …“ (`ordnerAbgleich.vorschau.zeile.nichtUebernommen`), er
  folgt jeder Änderung von Auswahl und Entscheidung; „Anwenden (n)“ und die Erklärung zählen
  sie nicht. Status „Datei wiederhergestellt“ mit Kurzfassung „fehlt im Ordner: …“.

### Geändert

- `wendeAn` überspringt ausgewählte Zeilen nur noch, wenn die Vorschau das vorhergesagt hat
  (gleicher Grund). Findet die Verweisprüfung beim Einlesen etwas, das der Plan nicht kannte,
  heißt das „Plan veraltet“ (R5). Überspringt die Domäne selbst Zeilen, nennt das Ergebnis sie
  zusätzlich in einem Hinweis.
- Der Grund für eine Zeile, die an einer nicht ausgewählten neuen hängt, lautet jetzt „Wird
  nicht übernommen, solange <Art> „<Titel>“ nicht übernommen wird (<Stelle>).“

## 0.3.0 — 2026-12-22

K12 (Vorhaben `docs/vorhaben/2026-12-kit-kern.md`): Befunde der zweiten Sichtprüfung im
Daily-Tracker — Laufzeit, Folge-Ablehnungen der Vorprüfung, Dativ. Rein additiv; bestehende
Signaturen unverändert.

### Neu — `OrdnerAbgleichCoreKit`

- **Zeitmessung je Phase:** `OrdnerAbgleichEngine.messung: OrdnerMessMelder?` (Standard `nil`)
  meldet jede Phase von `plane`, `schreibe` und `wendeAn` (`abbild`, `ordnerLesen`,
  `lies.app`, `lies.ordner`, `signatur.*`, `verweise`, `einordnen`, `vorpruefung`, `einlesen`,
  `hinausPlanen`, `schreiben`, `stand`; beim Anwenden mit Präfix `anwenden.` bzw. `nachher.`).
  Dazu `OrdnerMesswert` (`phase`, `dauer`, `sekunden`), `OrdnerMessMelder`
  (`@Sendable (OrdnerMesswert) -> Void`), `OrdnerMessSammler` (sammelt threadsicher,
  `summeJePhase`, `bericht`, `leere()`) und `OrdnerMessen.miss(_:_:_:)` (sync/async) für
  eigene Schritte der App. Jede Phase ist zugleich ein Signpost-Intervall „Phase“
  (Subsystem `OrdnerAbgleichKit`, Kategorie `Phasen`) für Instruments.
- **`OrdnerAbgleichDomaene.pruefeVorabMitFolgen(_:)`** (optional, Standard: `pruefeVorab`
  ohne Ursachen) und **`OrdnerVorabGrund`** (`grund`, `folgeVon`): Ablehnungen der
  Vorprüfung, die nur an einer anderen hängen, stehen mit Ursache in der Untergruppe
  „Als Folge abgelehnt“ (R13, R14). Eine Folge-Ablehnung macht eine bereits ursächlich
  abgelehnte Zeile nicht zur Folge.
- **`OrdnerArtDarstellung.mehrzahlDativ`** (neuer letzter Parameter `mehrzahlDativ:` im
  Initialisierer, Standard: aus `mehrzahl` abgeleitet, `OrdnerArtDarstellung.dativ(_:)`):
  „Verwendet in 18 Tagen“, „5 Einträgen und 2 Zielen“.

### Behoben

- **Laufzeit:** `OrdnerYAML.serialisiere` prüfte jeden Skalar mit sechs zur Laufzeit gebauten
  regulären Ausdrücken (≈ 0,5 ms je Wert); bei rund 360 Objekten kostete jedes Abbild mehrere
  Sekunden, beim Anwenden dreimal. Jetzt Vorfilter über das erste Zeichen und vorab übersetzte
  Ausdrücke, Ergebnis unverändert (R15). Testdomäne mit 5.000 Notizen: Planen 51,5 s → 15,7 s,
  Anwenden 83,4 s → 28,7 s (Phase `abbild` 31,5 s → 2,2 s).
- „n von m Objekten“ in der Bestätigung (statt „Objekte“).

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

### Neu — `OrdnerAbgleichCoreKit` (K8)

- **`OrdnerAbgleichKonfiguration.manifestZusatz: [String: String]`** (Standard `[:]`, neuer
  letzter Parameter `manifestZusatz:` im Initialisierer): informative Zusatzfelder der
  Manifestdatei, z. B. `app`, `schema`. Geschrieben sortiert nach `formatVersion`, beim Lesen
  übergangen, ohne Einfluss auf Signaturen; ein Schlüssel `formatVersion` wird übergangen.

### Neu — `OrdnerAbgleichCoreKit` (K9): Vorprüfung gegen den Bestand

Rein additiv; bestehende Signaturen unverändert, ohne eigene Implementierung ändert sich nichts.

- **`OrdnerAbgleichDomaene.pruefeVorab(_:)`**
  `func pruefeVorab(_ auftrag: OrdnerVorpruefAuftrag<Dokument>) async -> [OrdnerKennung: String]`
  — optional (Standard: leer), MainActor wie `abbild()`. Die Engine ruft sie bei `plane`,
  `schreibe` und `wendeAn` nach dem Einordnen auf. Abgelehnte `herein`-Zeilen werden
  `abgelehnt(grund:)` (Abhängiges fällt mit wie bei R9); bei Konflikt, „außen gelöscht“ und
  „in der App gelöscht“ wird die bestandsändernde Entscheidung gesperrt. Ein abweichendes Urteil
  beim Anwenden ist „Plan veraltet“ (Referenz R13).
- **`OrdnerVorpruefAuftrag<Dokument>`**: `einlesen: [OrdnerEinleseZeile]`,
  `loeschen: [OrdnerLoeschZeile]`, `app`, `ordner` (je Kennung → Objekt).
- **`OrdnerPlanZeile.sperrGrund: String?`** (neuer letzter Parameter `sperrGrund:` im
  Initialisierer, Standard `nil`).
- **`OrdnerEntscheidung.gesperrte(fuer:)`**: die gesperrte Entscheidung einer Zeile;
  `OrdnerEntscheidung.moeglich(fuer:…)` lässt sie weg.

### Geändert — `OrdnerAbgleichViewKit` (K9)

- Gesperrte Entscheidungen erscheinen nicht im Menü; an der Zeile und im Detail steht
  „„<Entscheidung>“ ist nicht möglich: <Grund>“ (`ordnerAbgleich.vorschau.zeile.gesperrt`,
  `ordnerAbgleich.vorschau.detail.gesperrt`). Ablehnungen der Vorprüfung stehen wie jede
  Ablehnung in der Gruppe „Abgelehnt“ mit Grund.

### Behoben — geteilte Dateien (K8, Referenz R12)

- Eine Datei, die mehrere Objekte nennen (z. B. inhaltsadressierte Bilder), wurde in den
  Papierkorb gelegt, wenn ein Objekt sie nicht mehr nannte, während ein anderes, unangetastetes
  Objekt (Konflikt) sie noch nannte. Jetzt wird nur entfernt, was kein Objekt des neuen
  Abbilds mehr nennt und was nicht geschützt ist (Referenzzählung, auch für „Im Ordner
  entfernen“).
- Ein Objekt, das eine geteilte Datei mit einem unangetasteten Objekt hat, galt als blockiert
  („nicht geschrieben“), obwohl die Datei schon mit dem gewünschten Inhalt im Ordner lag. Jetzt
  wird es abgeglichen; nur ein abweichender Inhalt blockiert weiterhin (R8).
- Wird eine geteilte Datei außen ersetzt und eingelesen, wandert die alte Fassung, die die App
  laut Stand geschrieben hat, in den Papierkorb — nur mit dem Hash aus dem Stand, sonst bleibt
  sie als „nicht zugeordnet“ liegen.

### K10 — Befunde der ersten Simulatorprüfung beim Abnehmer (2026-12-22)

Rein additiv; bestehende Signaturen unverändert.

**Neu — `OrdnerAbgleichCoreKit`**

- **`OrdnerAbgelehnt.folgeVon: [OrdnerKennung]`** (neuer letzter Parameter `folgeVon:` im
  Initialisierer, Standard `[]`): Der Leser meldet, dass eine Datei nur wegen anderer
  abgelehnter Einträge abgelehnt ist.
- **`OrdnerPlanZeile.folgeVon: [OrdnerKennung]`** (neuer letzter Parameter, Standard `[]`) und
  **`OrdnerPlanZeile.istFolgeAblehnung: Bool`**.
- **`OrdnerYAML.serialisiere(_ knoten: Node) throws -> String`** — für Apps mit eigenem
  Knotenbaum; Emoji als Zeichen, mehrdeutige Texte gequotet (Referenz R15).
- **`OrdnerYAML.brauchtAnfuehrungszeichen(_ text: String) -> Bool`**.
- **`OrdnerFeldAnzeige`** (`.wert(String)`, `.text(String)`, `.ausblenden`) und
  **`OrdnerStandardDifferenz.differenz(alt:neu:altKanon:neuKanon:titel:anzeige:)`**: lesbare
  Darstellung je Feld durch die App, Langtexte als Textvergleich.

**Behoben — `OrdnerAbgleichCoreKit`**

- Ordner und App liefen dauerhaft auseinander: Eine seit dem Stand **unveränderte**, vom Leser
  abgelehnte Ordnerfassung (z. B. Verweis auf ein außen gelöschtes Ziel, das die App im selben
  Lauf löschte) blieb für immer „abgelehnt“ und wurde auch von „In Ordner schreiben“ nicht neu
  geschrieben. Jetzt gilt sie als „Ordner = Stand“; die App-Fassung wird hinausgeschrieben
  (Referenz R14). Eine außen geänderte abgelehnte Fassung bleibt geschützt.
- Ablehnungen kaskadierten: Folge-Ablehnungen gibt es nur noch an abgelehnten **neuen**
  Objekten, sie sind als solche markiert; alle eigenständigen Gründe werden gesammelt.
- Verweis auf eine unbekannte Kennung: eigene Meldung „verweist auf …, das es weder im Ordner
  noch in der App gibt.“
- „Gehört zu keinem Objekt und bleibt liegen“ nannte Dateien, die ein abgelehntes Objekt oder
  ein Objekt der App noch nennt (z. B. ein geteiltes Bild) — jetzt mit Referenzzählung.
- Standard-Differenz: Textfelder mit Zeilenumbruch erscheinen als Textvergleich statt als Feld.
- YAML: Emoji außerhalb der BMP wurden als `"\U0001F465"` geschrieben; `00:00`, `y`, `n` und
  andere mehrdeutige Texte standen ohne Anführungszeichen (R15).
- Einzahl/Mehrzahl in allen Zähltexten der Engine.

**Geändert — `OrdnerAbgleichViewKit`**

- „Abgelehnt“: ursächliche Zeilen zuerst, Folge-Ablehnungen als eingeklappte Untergruppe
  „Als Folge abgelehnt (n)“ (`ordnerAbgleich.vorschau.gruppe.abgelehnt.folgen`), Zähler
  „u + n als Folge“, im Detail „Nur als Folge abgelehnt — hängt an …“.
- Einstieg: Beim Erscheinen werden Ordner und Stand neu gelesen und eine überholte Meldung
  „stimmen überein“ verworfen; sie trägt „Geprüft um …“.
- Einzahl/Mehrzahl („Enthält 1 Objekt, das …“, „1 Datei … bleibt liegen“, Massenlösch-Warnung).

### K11 — Folgewirkungen des Einlesens (2026-12-22)

Keine Schnittstellenänderung.

**Behoben — `OrdnerAbgleichCoreKit`**

- Ein Objekt, das nach dem Anwenden weder im Abbild der App noch im Ordner steht (außen
  gelöscht und „In der App löschen“, auch als Folgewirkung ohne eigene Entscheidung, etwa
  Kinder einer gelöschten Mappe), ließ Dateien außerhalb seines Ordners liegen, die die App für
  es geschrieben hatte (geteilte Bilder) — sie standen danach als „nicht zugeordnet“ im Plan.
  Jetzt wandern sie in den Papierkorb, wenn kein Objekt sie mehr nennt und ihr Hash dem Stand
  entspricht (Referenz R16, R4, R12).

**Belegt (Referenz R16)** — Nach `wendeAn` schreibt das Kit für alle Objekte das frische Abbild
hinaus, soweit sie nicht unangetastet bleiben (R2): auch Objekte, die erst durch das Anwenden
in der App anders geworden sind (Verweise entfernt, Lesehilfen mit neuem Titel), lesbare wie
abgelehnte Verweisende (R14). Außen geänderte, nicht eingelesene Fassungen bleiben unberührt.

### Tests

- Neue Suite „Folgewirkungen K11: frisches Abbild nach dem Anwenden“ (6 Tests je Ordner und
  Speicher-Ablage); die Testdomäne kennt `loeschenMitInhalt` (Mappe löscht ihre Notizen mit)
  und entfernt bei `loeschenEntferntVerweise` auch Verweise auf mitgelöschte Notizen.

- Neue Suite „Geteilte Dateien und Manifest-Zusatz“; die Testdomäne kennt inhaltsadressierte,
  von Notizen geteilte Bilder (`bilder/<hash>.bin`).
- Neue Suite „Vorprüfung gegen den Bestand“ (K9); die Testdomäne kennt gesperrte Mappen
  (`gesperrteMappen`) und geschützte Mappen mit Notizen (`mappenMitNotizenSchuetzen`).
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
