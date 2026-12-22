---
titel: OrdnerAbgleichKit – Kern und Vorschau-UI
typ: vorhaben
status: gebaut-ungeprüft
stand: 2026-12-22
bezug:
  - ../MaterialOrganizer/Shared/Features/Vorbereitung/OrdnerAbgleich/
  - ../MaterialOrganizer/docs/referenz/ordnerformat.md
  - ../MaterialOrganizer/docs/vorhaben/2026-11-ordner-abgleich/plan.md
erntet_nach:
  - docs/referenz/ordner-abgleich.md
---

# OrdnerAbgleichKit – Kern und Vorschau-UI

ID-Präfixe: `E` Entscheidungen, `K` Schritte, `A` Abnahme.

## 1 Ziel und Abgrenzung

Der Ordner-Abgleich des MaterialOrganizers wird als eigenes Swift-Paket verallgemeinert: Eine App
spiegelt einen Teilbestand als Dateibaum in einen vom Nutzer gewählten Ordner, ein externer Autor
(Claude Code) liest und ändert ihn, die App gleicht per Knopf mit Vorschau ab.

Das Kit liefert die Mechanik, die in jeder App gleich ist. Die App liefert ihre Fachlogik über
eine Andockstelle (E4).

**Nicht Teil:** Der MaterialOrganizer wird nicht angefasst und nicht umgestellt. Sein Code ist
Vorlage und wird nur gelesen. Kein Live-Abgleich, kein Datei-Watcher.

Erster Abnehmer ist der Daily-Tracker
(`../Daily-Tracker/docs/vorhaben/2026-12-ordner-abgleich.md`).

## 2 Ausgangslage

Gesichtet am 2026-12-21. Vorlage: 25 Dateien, rund 10.200 Zeilen, 188 Tests. Generisch sind
Zugriff, Datei-I/O, Kanon und Signatur, Stand, Einordner, Plan und Entscheidungen, Hinausplaner
mit Papierkorb, Neubeginn und Massenlösch-Schutz, Namensbildung, YAML-Hülle. Verwoben mit dem
MaterialOrganizer sind `OrdnerObjektArt` (geschlossenes Enum, auch im Stand), `OrdnerObjektDokument`
(geschlossenes Enum über DTOs), `elternThema`, die Pfadregeln im Hinausplaner sowie die
Sonderfälle Typst-Importe, Bildnamen und „nurHTML“.

## 3 Entscheidungen

- **E1 · Kopie, kein Umzug.** Die generischen Teile werden aus dem MaterialOrganizer kopiert und
  verallgemeinert. Der MaterialOrganizer zieht erst nach Abschluss seines eigenen Vorhabens um.
- **E2 · Zwei Produkte** nach dem Muster von KIKit: `OrdnerAbgleichCoreKit` (ohne SwiftUI) und
  `OrdnerAbgleichViewKit` (Vorschau-UI). `swift-tools-version` 6.4, iOS 27 und macOS 27,
  dieselben `appIsolationSettings` wie `../KIKit/Package.swift`, Bezeichner deutsch. Abhängigkeit:
  Yams, dieselbe Version wie im MaterialOrganizer.
- **E3 · Offene Typen statt MO-Enums.** Die Objektart ist ein offener, String-gestützter Typ, den
  die App definiert; im Stand steht sie als String. Das Elternobjekt ist eine allgemeine
  `OrdnerKennung?`. Das Dokument eines Objekts ist ein generischer Typ der App.
- **E4 · Eine Andockstelle je App** (Protokoll, Arbeitsname `OrdnerAbgleichDomaene`): Abbild
  (Modell → `[Pfad: Data]`), Leser (`[Pfad: Data]` → Objekte, derselbe Leser für Abbild und
  Ordner), Kanon je Objekt für die beiden Signaturen „alles“ und „lesbar“, Verweisprüfung,
  Differenz für die Vorschau, Dateibereich je Objekt, Anwenden (Einlesen und Löschen in einer
  Transaktion), Darstellung je Art (Bezeichnung, Symbol). Das Kit kennt kein SwiftData.
- **E5 · Sicherheitsverhalten wie in der Vorlage, unverändert:** Dreiwegevergleich App, Ordner,
  Stand als reine Funktion; ohne Entscheidung bleibt eine Konflikt- oder Löschzeile unangetastet;
  im Ordner wird nie endgültig gelöscht (Papierkorb-Unterordner mit Zeitstempel); eine Datei wird
  nur entfernt oder überschrieben, wenn ihr Hash dem Stand entspricht; Massenlösch-Schutz und
  „leerer Ordner = Neubeginn“; ein Plan, der sich seit der Vorschau geändert hat, wird verworfen.
- **E6 · Mehrere Objekte je Datei und ein Objekt aus mehreren Dateien** sind beide möglich; der
  Dateibereich kommt von der App (E4).
- **E7 · Namen sind einstellbar:** Manifestdatei, Papierkorb-Ordner, übergangene Wurzelordner
  (`.git` immer).
- **E8 · Der Stand liegt nicht im Ordner**, sondern je Ordner in Application Support der App
  (Schlüssel: Hash des Ordnerpfads), mit `formatVersion`.
- **E9 · Zugriff plattformneutral:** Bookmark unter iOS ohne, unter macOS mit
  `.withSecurityScope`; Lesen und Schreiben über `NSFileCoordinator` abseits des MainActors.
- **E10 · Tests brauchen keine App:** eine kleine Testdomäne im Testtarget (z. B. Notizen in
  Mappen) beweist den vollen Rundlauf gegen einen temporären Ordner. Tests laufen auf macOS.
- **E11 · Öffentlich ist eine Entscheidung** (wie `../KIKit/CLAUDE.md`): `public` nur, was eine
  App braucht.

## 4 Umsetzungsschritte

- [x] K1 · Paketgerüst, `CLAUDE.md`, `README.md`, `CHANGELOG.md`, `.gitignore`; Zugriff
  (Bookmark, Scope), koordinierte Datei-I/O, Namensbildung, YAML-Hülle
- [x] K2 · Kanon, Signaturpaar, Stand und Stand-Store
- [x] K3 · Einordner (Dreiwegevergleich), Plan- und Zeilentypen, Entscheidungen, Neubeginn und
  Massenlösch-Schutz
- [x] K4 · Hinausplaner und Schreiber mit Papierkorb und Hash-Schutz
- [x] K5 · Andockstelle und Engine (`plane`, `wendeAn`, `schreibe`), Testdomäne mit Rundlauf-Tests
- [x] K6 · `OrdnerAbgleichViewKit`: Einstieg (Ordner wählen, „In Ordner schreiben“,
  „Abgleichen…“), Vorschau mit Gruppen, Abwahl je Zeile, Entscheidung je Konflikt- und
  Löschzeile, Detail mit Textvergleich, Ergebnisansicht
- [x] K7 · `docs/referenz/ordner-abgleich.md`: Regeln des Kits und Anleitung „So dockt eine App an“
- [x] K8 · Geteilte Blob-Dateien und Manifest-Zusatzfelder: Referenzzählung beim Entfernen über
  alle Objekte des Abbilds (R12), keine Blockade bei inhaltsgleicher geteilter Datei,
  `OrdnerAbgleichKonfiguration.manifestZusatz`; Testdomäne mit geteilten Bildern
- [x] K9 · Vorprüfung gegen den Bestand schon beim Planen: optionale Andock-Methode
  `pruefeVorab` (Standard: nichts abzulehnen), Engine macht `herein` daraus „abgelehnt“ mit
  Grund und sperrt bei Konflikt und Löschung die bestandsändernde Entscheidung, `wendeAn` prüft
  erneut („Plan veraltet“); ViewKit zeigt den Grund; Referenz R13
- [x] K10 · Befunde der ersten Simulatorprüfung im Daily-Tracker (dort Log 2026-12-22):
  unveränderte abgelehnte Ordnerfassungen blockieren nicht (R14), Folge-Ablehnungen nur an
  neuen Objekten und als eigene Untergruppe, alle Gründe gesammelt, Meldung für unbekannte
  Kennung, Referenzzählung für „bleibt liegen“, Einzahl/Mehrzahl, YAML (Emoji, mehrdeutige
  Texte; R15), Einstieg ohne überholte Meldung, lesbare Differenz je Feld
- [x] K11 · Folgewirkungen des Einlesens (Daily-Tracker S12, dort Log 2026-12-22): nach
  `wendeAn` für alle Objekte das frische Abbild, Belege in der Testdomäne (lesbare Verweisende,
  abgewählte, ausgewählte mit Verweis auf Gelöschtes, Lesehilfen, Cascade ohne Entscheidung);
  Dateien beidseitig gelöschter Objekte außerhalb ihres Ordners in den Papierkorb (R16)
- [x] K12 · Befunde der zweiten Simulatorprüfung im Daily-Tracker (dort Log 2026-12-22, S13):
  Zeitmessung je Phase (`OrdnerAbgleichEngine.messung`, Signposts), YAML-Quoting ohne
  Laufzeit-Regex, Folge-Ablehnungen der Vorprüfung (`pruefeVorabMitFolgen`,
  `OrdnerVorabGrund`), Dativ der Mehrzahl (`mehrzahlDativ`); Laufzeit-Suite mit 2.500/5.000
  Notizen; 0.3.0
- [x] K13 · Befunde der dritten Simulatorprüfung im Daily-Tracker (dort Log 2026-12-22, S14):
  weiche Verweise (`OrdnerVerweisAngabe.weich`), nichts still überspringen (R17:
  `OrdnerPlanZeile.haengtAn`, `OrdnerAbgleichPlan.nichtUebernommen`, Hinweis an der Zeile,
  Zähler, unvorhergesagte Verweisablehnung = „Plan veraltet“), außen fehlende Dateien werden
  wiederhergestellt (R14, `OrdnerHinausArt.wiederherstellen`); 0.4.0

## 5 Abnahme

- [x] A1 · Paket baut für iOS und macOS — iOS-Simulator-Build und macOS-Build grün (2026-12-22, zuletzt mit K13)
- [x] A2 · Alle Tests grün auf macOS; die übernommenen Tests zu Einordnung, Stand, Signatur,
  Namen und Entscheiden sind dabei
- [x] A3 · Rundlauf der Testdomäne: schreiben, außen ändern, anlegen, verschieben, löschen,
  Konflikt, fehlerhafte Datei; jeweils Plan und Ergebnis geprüft
- [x] A4 · Kein App-Name und kein Modelltyp einer App im Paket — geprüft per Suche in `Sources/` am 2026-12-22 (nur Herkunftsvermerke in Kommentaren)
- [x] A5 · Vorschau-UI im Daily-Tracker gesehen — nicht gebaut (Prüfung läuft über das
  Daily-Tracker-Vorhaben)

## 6 Log

### 2026-12-21 · K1–K5 und K7 gebaut

- **Absicht:** Kern des Kits aus der Vorlage (MaterialOrganizer, nur gelesen) verallgemeinern:
  Gerüst, Zugriff, Ablagen, Format, Kanon und Stand, Einordnung, Hinausplaner und Schreiber,
  Andockstelle und Engine, Testdomäne, Referenz.
- **Prüfung:** `xcb -scheme OrdnerAbgleichKit-Package -destination 'platform=macOS' test` →
  46 Tests (94 Testfälle mit Argumenten) in 7 Suiten grün; iOS-Simulator-Build grün. Rundläufe
  laufen jeweils gegen einen temporären Ordner und gegen `OrdnerSpeicherAblage`.
- **Ergebnis:** 21 Quelldateien in `OrdnerAbgleichCoreKit`, ViewKit als leeres Gerüst (K6 offen).
  A1–A4 sind aus Sicht des Umsetzers erfüllt, abgehakt wird nach Durchsicht durch die Hauptsitzung.
- **Änderung — Entscheidungen beim Bauen:**
  - *Art offen als String-Struct* (`OrdnerArt`) statt `associatedtype`: Plan und Zeilen bleiben
    nicht generisch, das ViewKit braucht keinen Typparameter. *Kennung* ist ein Text-Struct
    (`OrdnerKennung`), damit eine App auch ein Datum als Kennung nehmen kann.
  - *Binärdaten träge* (`OrdnerDateiInhalt`: Hash immer, Bytes im Speicher, als Datei-URL oder
    über einen Lader). Ordnerdateien ab `grosseDateiAb` (1 MiB) werden gestreamt gehasht und
    bleiben auf der Platte; die App liefert Bilder im Abbild als Hash + Lader. Geladen wird nur
    beim Schreiben eines geänderten Inhalts oder beim Einlesen. Begründung: Bestände mit
    mehreren GB Bildern dürfen nie ganz im Speicher liegen; eine Form für Ordner, Abbild und
    Speicher-Ablage hält Einordner und Schreiber gleich. Nachteil: Jeder Plan hasht große
    Ordnerdateien neu (kein Hash-Cache).
  - *Datei-I/O hinter `OrdnerAblage`* (Ordner koordiniert über `NSFileCoordinator`, Speicher
    über `Mutex`), damit die Engine ohne Platte testbar ist.
  - *Manifest* (`ordner.yaml`, `formatVersion`) verwaltet das Kit; der Leser der App sieht es nicht.
- **Änderung — Abweichungen von der Vorlage:**
  - Schreiber zusätzlich strenger: Auch Überschreiben verlangt, dass die Datei seit dem Lesen
    unverändert ist (Vorlage prüfte das nur beim Entfernen); sonst Hinweis, Objekt blockiert,
    Stand-Eintrag bleibt.
  - Gemeinsame Dateien (E6): Geschützt sind die Pfade unangetasteter Objekte auf Ordner- **und**
    App-Seite (verallgemeinert die `tags.yaml`-Regel der Vorlage).
  - `nichtUebernommen` ohne Grund-Payload; entfallen sind HTML-, Typst-, Bild- und
    Dashboard-Sonderfälle, Diagnose-Datei und Sync-Hinweis (MaterialOrganizer-spezifisch).
  - Verweisprüfung, Ringprüfung und Doppelkennungs-Prüfung liegen im Kit (über `verweise`,
    `innereKennungen`), nicht mehr im Leser der App.
- **Offen:** K6 (ViewKit); persistenter Hash-Cache für große Ordnerdateien; Yams löst auf
  6.4.1 auf (Regel „ab 6.2.2“).

### 2026-12-21 · K6 gebaut (Vorschau-UI)

- **Absicht:** `OrdnerAbgleichViewKit` nach der Vorlage des MaterialOrganizers (nur gelesen),
  generisch über `OrdnerAbgleichDomaene`: Einstiegsansicht zum Einbetten mit einer Zeile,
  Vorschau, Detail, Ergebnis; ViewModel-Tests.
- **Prüfung:** `xcb -scheme OrdnerAbgleichKit-Package -destination 'platform=macOS' test` →
  69 Tests in 9 Suiten grün (CoreKit 46 Tests in 7 Suiten unverändert, ViewKit 23 Tests in 2
  Suiten); iOS-Simulator-Build grün, ohne Warnungen. Sichtprüfung im Paket nicht möglich (A5,
  über das Daily-Tracker-Vorhaben).
- **Ergebnis:** 11 Quelldateien unter `Sources/OrdnerAbgleichViewKit/` (`Modell/`,
  `Ansichten/`). Öffentlich nur `OrdnerAbgleichAnsicht` und `OrdnerAbgleichViewModel`;
  Einbettung und Identifier-Liste in `docs/referenz/ordner-abgleich.md` §4. CoreKit-API
  unverändert. CHANGELOG 0.2.0.
- **Änderung — Entscheidungen beim Bauen:**
  - *ViewModels ohne Typparameter:* Die Engine steckt hinter einem internen Protokoll
    (`OrdnerAbgleichDienst`), die Herkunft der Ablage hinter `OrdnerQuelle` (gemerkter Ordner,
    fester Ordner, beliebige Ablage). Der feste Ordner ist der DEBUG-Weg für den Simulator,
    die Ablage der Weg für Tests und SwiftUI-Vorschauen.
  - *„herein“ in drei Gruppen* (neu, geändert, verschoben), je mit „Alle“/„Keine“; Gruppen
    mit Entscheidungen zuerst, „Wird hinausgeschrieben“ und „Nicht übernommen“ am Ende.
  - *Große Pläne:* Gruppen, Index je Kennung, angebotene Entscheidungen und Zähler je Gruppe
    werden einmal je Plan gerechnet und bei Auswahl/Entscheidung fortgeschrieben; Gruppen über
    500 Zeilen beginnen eingeklappt. Test mit 20.000 Zeilen.
  - *Ohne Entscheidung sichtbar:* An jeder offenen Konflikt- und Löschzeile steht „Ohne
    Entscheidung: bleibt unangetastet“; die Zusammenfassung zählt die offenen Zeilen.
  - Entfallen gegenüber der Vorlage: Ort der Vorschau (Dashboard), Sync-Hinweis, HTML-Altbestand,
    Hinweis auf den Komplettexport (MaterialOrganizer-spezifisch).
  - *Testdomäne geteilt:* `TestDomaene.swift` sowie Beispielbestand `K` und `Zeitgeber` liegen im
    Hilfstarget `OrdnerAbgleichTestHilfen` (`Tests/OrdnerAbgleichTestHilfen/`, kein Produkt);
    beide Testtargets importieren es `@testable`. `TestUmgebung` bleibt im CoreKit-Testtarget.
- **Offen:** A5 (Sichtprüfung im Daily-Tracker). `CLAUDE.md` des Pakets nennt die Testdomäne
  noch „im Testtarget“ — nachziehen. Kein Git-Tag für 0.1.0/0.2.0.

### 2026-12-21 · K8 gebaut (geteilte Dateien, Manifest-Zusatz)

- **Absicht:** Rückmeldung des ersten Abnehmers: Bilder liegen inhaltsadressiert unter
  `bilder/<hash>.<ext>`, eine Datei gehört zu mehreren Objekten. Verhalten beim Hinausschreiben
  und Entfernen prüfen und absichern; dazu informative Zusatzfelder im Manifest.
- **Prüfung:** `xcb -scheme OrdnerAbgleichKit-Package -destination 'platform=macOS' test` →
  CoreKit 54 Tests in 8 Suiten grün (neu: Suite „Geteilte Dateien und Manifest-Zusatz“, 8
  Tests, je Ordner und Speicher-Ablage), ViewKit 23 Tests in 2 Suiten grün; iOS-Simulator-Build
  grün. Gegenprobe: Die neue Suite gegen den alten Hinausplaner scheitert mit 20 Befunden in 4
  Tests.
- **Ergebnis:** Drei Fehler im Hinausplaner behoben (CHANGELOG 0.2.0, Referenz R8/R10/R12):
  (1) Nannte ein Objekt eine geteilte Datei nicht mehr, während ein unangetastetes (Konflikt)
  sie noch nannte, wanderte sie in den Papierkorb — alte Pfade wurden ohne Schutzprüfung
  entfernt. (2) Ein Objekt mit einer geteilten Datei eines unangetasteten Objekts galt als
  blockiert und behielt seinen alten Stand, obwohl die Datei inhaltsgleich vorlag. (3) Die alte
  Fassung einer außen ersetzten geteilten Datei blieb nach dem Einlesen als „nicht
  zugeordnet“ liegen.
- **Änderung — Entscheidungen beim Bauen:**
  - *Referenzzählung im Hinausplaner:* Entfernt wird (alte Pfade, „Im Ordner entfernen“, laut
    Stand verwaiste Dateien) nur, was kein Objekt des neuen Abbilds nennt und nicht geschützt
    ist. Das Sicherheitsverhalten (E5) bleibt: Es wird nur seltener entfernt; Verwaistes nur mit
    dem Hash aus dem Stand.
  - *Inhaltsgleich ist keine Blockade:* Eine geschützte Datei, die im Ordner schon den Inhalt
    hat, den ein anderes Objekt schreiben will, steht im Auftrag (zählt als unverändert) und
    blockiert nicht. Weicht der Inhalt ab, bleibt R8 (blockiert).
  - *Manifest-Zusatz* als `[String: String]`, je Feld einzeln YAML-kodiert, sortiert —
    deterministisch; API additiv (Standardwert leer).
- **Offen:** keine.

### 2026-12-21 · K9 gebaut (Vorprüfung gegen den Bestand)

- **Absicht:** Rückmeldung des ersten Abnehmers: `lies(_:seite:)` ist `nonisolated` und kennt
  den Bestand nicht. Regeln, die ihn brauchen (Art einer Kategorie mit Einträgen, Verschieben in
  eine Kategorie anderer Form), konnte die App nur in `wendeAn` prüfen — der Nutzer sah sie erst
  als „übersprungen“ im Ergebnis statt als „abgelehnt“ in der Vorschau.
- **Prüfung:** `xcb -scheme OrdnerAbgleichKit-Package -destination 'platform=macOS' test` →
  CoreKit 60 Tests in 9 Suiten grün (neu: Suite „Vorprüfung gegen den Bestand“, 6 Tests, je
  Ordner und Speicher-Ablage), ViewKit 24 Tests in 2 Suiten grün (neu: „Vorprüfung der App“);
  iOS-Simulator-Build grün. Gegenprobe: ohne den Aufruf der Vorprüfung in der Engine scheitert
  die neue Suite (6 Tests, 56 Befunde).
- **Ergebnis:** Neue Andock-Methode
  `func pruefeVorab(_ auftrag: OrdnerVorpruefAuftrag<Dokument>) async -> [OrdnerKennung: String]`
  mit Standard `[:]`, neuer Typ `OrdnerVorpruefAuftrag`, `OrdnerPlanZeile.sperrGrund`,
  `OrdnerEntscheidung.gesperrte(fuer:)`; Engine-Teil in `Einordnung/OrdnerVorpruefung.swift`.
  Rein additiv, bestehende Signaturen unverändert (CHANGELOG 0.2.0, Referenz R13 und §3.3).
- **Änderung — Entscheidungen beim Bauen:**
  - *Auftrag wie beim Einlesen:* `einlesen` (`OrdnerEinleseZeile`: herein, Konflikt, in der App
    gelöscht) und `loeschen` (`OrdnerLoeschZeile`: außen gelöscht mit „In der App löschen“),
    dazu `app` und `ordner` — dieselben Typen wie `OrdnerEinleseAuftrag`, damit die App eine
    Regel für Vorprüfung und `wendeAn` teilen kann. Nicht werfend: Was die App nicht prüfen kann,
    lehnt sie nicht ab; `wendeAn` bleibt der Rückfall.
  - *`herein` wie eine Ablehnung des Kits:* Die Gründe gehen in die Verweisprüfung (R9) als
    erste Ablehnungen, der Fixpunkt nimmt Abhängiges mit (Lage oder Verweis auf ein neues
    abgelehntes Objekt), dann wird neu eingeordnet. Ein abgelehntes geändertes Objekt zieht
    seine Kinder nicht mit (es bleibt in der App bekannt) — wie bei „Art gewechselt“.
  - *Konflikt und Löschung: Entscheidung sperren statt ablehnen.* Die Zeile behält ihre
    Einordnung und bekommt `sperrGrund`; `OrdnerEntscheidung.moeglich` lässt „Ordner
    übernehmen“ / „In der App löschen“ / „Wieder einlesen“ weg, „App behalten“ / „Wieder
    hinausschreiben“ / „Im Ordner entfernen“ bleiben. Engine (`gueltig(fuer:)`) und ViewKit
    (Menü, Sammelentscheidung) richten sich ohne weitere Änderung danach.
  - *Erneute Prüfung beim Anwenden* über das vorhandene „Plan veraltet“: Die Vorprüfung ist
    Teil der Rechnung, die `wendeAn` neu macht; ein anderes Urteil ändert Zeilen oder
    `sperrGrund` und damit den Vergleich.
- **Offen:** Sichtprüfung der Sperr-Anzeige im Daily-Tracker (A5).

### 2026-12-22 · K10 gebaut (Befunde der ersten Simulatorprüfung)

- **Absicht:** Die erste Sichtprüfung im Daily-Tracker (dessen Vorhaben
  `2026-12-ordner-abgleich`, Log 2026-12-22) fand: Ordner und App liefen nach „In der App
  löschen“ dauerhaft auseinander (verweisender Tageseintrag blieb „abgelehnt“, auch „In Ordner
  schreiben“ half nicht); 57 kaskadierende Ablehnungen mit irreführender Meldung; ein Hinweis
  nannte ein geteiltes Bild „verwaist“; „Konflikt“ ohne echten Konflikt; Emoji escaped und
  `00:00` ungequotet in YAML; überholter Status im Einstieg; falsche Einzahl.
- **Prüfung:** `xcb -scheme OrdnerAbgleichKit-Package -destination 'platform=macOS' test` →
  CoreKit 75 Tests in 12 Suiten grün, ViewKit 27 Tests in 3 Suiten grün (neu: „Befunde K10:
  unverändert, Folge-Ablehnungen, Stand“, „YAML-Hülle K10“, „Standard-Differenz K10“, „Befunde
  K10 in der Vorschau“; Item-1-Tests je Ordner und Speicher-Ablage mit strengem Leser der
  Testdomäne); iOS-Simulator-Build grün. Zwei bestehende Erwartungen angepasst: neue Meldung
  für unbekannte Ziele; das alte geteilte Bild nach außen ersetztem Bild gilt nicht mehr als
  „bleibt liegen“ (es wandert in den Papierkorb).
- **Ergebnis:**
  - *Ursache „auseinandergelaufen“:* Der Leser der App lehnte einen unveränderten Tageseintrag
    ab, weil sein Verweisziel im Ordner fehlte; abgelehnte Bereiche sind geschützt, der Stand
    wurde nie fortgeschrieben (daraus auch der Schein-Konflikt). Neu R14: Eine abgelehnte
    Fassung, deren Dateien exakt den Stand-Hashes gleichen, zählt als „Ordner = Stand“ (in
    `OrdnerUnveraendertPruefung.trenne`, nach der Verweisprüfung, ebenso nach der
    Vorprüfung); Hinausplaner nimmt den Stand-Eintrag als alte Fassung.
  - *Folge-Ablehnungen:* `OrdnerAbgelehnt.folgeVon`, `OrdnerPlanZeile.folgeVon` /
    `istFolgeAblehnung`; Gründe gesammelt; ViewKit-Untergruppe.
  - *YAML:* `OrdnerYAML.serialisiere(_:)` mit Platzhaltern aus dem privaten Bereich für
    Zeichen außerhalb der BMP (libyaml hält sie für nicht druckbar) und Quoting nach
    `brauchtAnfuehrungszeichen(_:)`.
  - *Differenz:* `OrdnerFeldAnzeige` und `differenz(…anzeige:)`; Langtexte als Textvergleich.
- **Änderung — Entscheidungen beim Bauen:**
  - *Unverändert heißt Hash-gleich in beide Richtungen*, nicht „Signatur gleich“: Der Leser
    hat ja kein Objekt geliefert. Teilen sich Kennungen einen Bereich, nur wenn alle frei sind
    (Fixpunkt) — eine geänderte Nachbarfassung hält den Bereich geschützt.
  - *Folge nur ohne eigenen Grund:* Hat ein Objekt einen eigenen Grund, ist es ursächlich.
  - *Kein eigener DEBUG-Weg:* Das Paket hat keine Sichtprüfung; die Lagen stellt die
    Testdomäne her (`strengeVerweise`, `loeschenEntferntVerweise`).
- **Offen:** Im Daily-Tracker nachzuziehen (eigener YAML-Schreiber, eigener Leser,
  Differenz je Feld) und dort im Simulator zu prüfen (A5).

### 2026-12-22 · K11 gebaut (Folgewirkungen des Einlesens)

- **Absicht:** Im Daily-Tracker schlug `FolderSyncFindingsTests` „„In der App löschen“ schreibt
  die Tage neu“ fehl (Tagesdatei nannte den gelöschten Eintrag noch). Feststellen, ob das Kit
  nach `wendeAn` Folgewirkungen in der App nicht hinausschreibt.
- **Prüfung:** Neue Suite „Folgewirkungen K11“ (`OrdnerFolgewirkungK11Tests`, je Ordner und
  Speicher-Ablage): lesbare Verweisende an drei Stellen, „In der App löschen“, Stand trägt die
  neuen Fassungen; ein abgewählter, außen geänderter Verweisender bleibt byte-gleich; ein
  ausgewählter mit Verweis auf das Gelöschte wird übersprungen; Titel außen geändert →
  Lesehilfen aller Verweisenden im selben Lauf; Bild des Gelöschten; Mappe gelöscht, Notizen per
  Cascade ohne eigene Entscheidung, danach Ordner = Abbild. `xcb -scheme
  OrdnerAbgleichKit-Package -destination 'platform=macOS' test` → CoreKit 81 Tests in 13
  Suiten, ViewKit 27 Tests in 3 Suiten grün; iOS-Simulator-Build grün.
- **Ergebnis:**
  - *Kit schreibt Folgewirkungen richtig hinaus:* `OrdnerHinausPlaner.plane` nimmt jedes Objekt
    des neuen Abbilds, dessen Plan-Zeile nicht geschützt ist (`unveraendert`, `hinaus` …); der
    Schreiber überschreibt, wo der Ordner dem Gelesenen entspricht. Lesbare Verweisende
    (Leser lehnt nicht ab) waren schon richtig; die drei Fälle mit Lesehilfen bzw. Verweisen
    sind grün ohne Codeänderung. Ursache des App-Fehlschlags liegt in der App (dort S12): Die
    Tagesdatei nannte den gelöschten Eintrag als **verwaisten Verweis-Wert** eines anderen
    Abschnitts (BW7) — gewollt; die Erwartung des Tests war zu grob.
  - *Gefundene Lücke (rot belegt, dann behoben):* Dateien außerhalb des Objektordners (geteilte
    Bilder) eines beidseitig gelöschten Objekts blieben liegen und standen als „nicht
    zugeordnet“ im Plan; die zwei Tests dazu waren mit dem Stand von 44e71f9 rot. Neu am Ende
    der Objektschleife in `OrdnerHinausPlaner.plane`: Plan-Zeilen ohne Objekt im neuen Abbild,
    im Ordner und unter den abgelehnten Objekten, mit Stand-Eintrag → Dateien des Stands mit
    gleichem Hash, die keiner nennt und nicht geschützt sind, in den Papierkorb.
  - *Festgehalten, nicht geändert:* Eine ausgewählte Ordnerfassung, die auf ein im selben Lauf
    gelöschtes Objekt verweist, wird übersprungen (Engine `liesEin`: Zu Löschendes gilt als
    unbekannt). Danach ist sie abgelehnt (Verweis ins Leere); korrigiert außen ist sie ein
    Konflikt, weil die App den Verweis als Folgewirkung schon entfernt hat.
- **Änderung:** `Sources/OrdnerAbgleichCoreKit/Hinaus/OrdnerHinausPlaner.swift`; Testdomäne
  `loeschenMitInhalt`, `loeschenEntferntVerweise` auch für mitgelöschte Notizen; Referenz R16;
  CHANGELOG (keine Schnittstellenänderung).
- **Offen:** Im Daily-Tracker die zugehörigen Tests (S12) laufen lassen und im Simulator prüfen.

### 2026-12-22 · K12 gebaut (zweite Sichtprüfung im Daily-Tracker)

- **Absicht:** Befunde B (Laufzeit), D (Folge-Ablehnungen der Vorprüfung) und E (Dativ) der
  zweiten Sichtprüfung im Daily-Tracker, soweit sie im Kit liegen.
- **Messung vorher (neue Suite `OrdnerLaufzeitK12Tests`, Testdomäne, Debug, macOS):** 2.500
  Notizen: schreiben 16,7 s, planen 19,0 s, anwenden 35,8 s; 5.000: schreiben 35,1 s, planen
  51,5 s, anwenden 83,4 s (Obergrenze 60 s gerissen). Phasen (5.000): `abbild` 31,5 s, je
  `lies.*` 6–8 s, `ordnerLesen` 3,6 s, Einordnen < 0,1 s; beim Anwenden `abbild` dreimal.
- **Ursache:** `OrdnerYAML.brauchtAnfuehrungszeichen` (K10) baute je Skalar sechs `Regex`
  zur Laufzeit; Mikromessung 10.000 Werte 4,94 s, `serialisiere` für 2.000 Dokumente 12,1 s.
- **Änderung:** Vorfilter über das erste Zeichen, Wortliste als `Set`, vorab übersetzte
  Ausdrücke (`MehrdeutigRegex`) — gleiche Ergebnisse (bestehende YAML-Tests grün). Mikromessung
  danach 0,02 s bzw. 0,1 s. Neu `Engine/OrdnerMessung.swift` (Messwert, Melder, Sammler,
  `OrdnerMessen.miss` mit Signposts), Phasen in Engine, Leser und Rechner;
  `pruefeVorabMitFolgen`/`OrdnerVorabGrund` in der Andockstelle, `OrdnerVorpruefung` und
  `OrdnerVerweisPruefung` tragen `folgeVon`; `OrdnerArtDarstellung.mehrzahlDativ`,
  ViewKit „Verwendet in …“ im Dativ, „n von m Objekten“. CHANGELOG 0.3.0, Referenz R13 und §5.
- **Messung nachher:** 2.500 Notizen: schreiben 4,0 s, planen 5,7 s, anwenden 10,0 s; 5.000:
  schreiben 9,2 s, planen 15,7 s, anwenden 28,7 s; Phasen (5.000): `abbild` 2,2 s,
  `lies.app` 4,9 s, `lies.ordner` 5,7 s (Leser der Testdomäne), `ordnerLesen` 1,4 s,
  `hinausPlanen` 2,7 s, `schreiben` 1,0 s. Faktor 2.500 → 5.000 ≈ 2,8 (Leser der Testdomäne);
  die Suite prüft < 60 s und Faktor < 4,5.
- **Tests:** `xcb -scheme OrdnerAbgleichKit-Package -destination 'platform=macOS' test` →
  CoreKit 84 Tests in 14 Suiten, ViewKit 27 Tests in 3 Suiten grün (neu: Laufzeit K12,
  Vorprüfung mit Ursache je Ablage, Dativ). iOS-Build über den Daily-Tracker (lokale
  Paketreferenz) grün.
- **Offen:** Sichtprüfung der Untergruppe „Als Folge abgelehnt“ und der Dativ-Texte im
  Daily-Tracker (dort S13).

### 2026-12-22 · K13 gebaut (dritte Sichtprüfung im Daily-Tracker)

- **Absicht:** Befunde G (Tag still übersprungen) und H (gelöschtes Bild ohne Ausweg) der
  dritten Sichtprüfung im Daily-Tracker, soweit sie im Kit liegen.
- **Ursache G:** `OrdnerAbgleichEngine.liesEin` prüfte die Verweise gegen Auswahl und
  Löschungen erst beim Anwenden und übersprang mit „verweist auf …, das es weder im Ordner noch
  in der App gibt“ — die Vorschau hatte die Zeile als „wird übernommen“ gezeigt. Verweise
  kannten nur „hart“.
- **Ursache H:** `OrdnerUnveraendertPruefung.trenne` verlangte jede Datei des Stands mit
  gleichem Hash; ein außen gelöschtes geteiltes Bild machte alle Nutzer zu „abgelehnt (Bild
  fehlt)“, und `OrdnerHinausPlaner` schützte die Datei, weil sie im Bereich einer Ablehnung lag.
- **Änderung:** `OrdnerVerweisAngabe.weich`; `OrdnerEinordner.ergaenzeAbhaengigkeiten` füllt
  `OrdnerPlanZeile.haengtAn` (harte Verweise und Lage auf außen Gelöschtes bzw. auf neue
  Ordnerobjekte); `OrdnerAbgleichPlan.nichtUebernommen` (Fixpunkt) und `einzulesen` in
  `OrdnerEntscheidung.swift`; `liesEin` überspringt genau die Vorhersage, eine sonstige
  Verweisablehnung ist `planVeraltet`, Domänen-Überspringen gibt einen Hinweis. `trenne` lässt
  fehlende Nebendateien zu (`fehlend`), der Einordner macht daraus `hinaus(.wiederherstellen)`
  mit `wiederherzustellen`; der Hinaus-Planer schreibt eine fehlende Datei auch im Bereich einer
  Ablehnung. ViewKit: Hinweis an der Zeile, Detail, Zähler, Erklärung, Status „Datei
  wiederhergestellt“. Testdomäne: Option `weicheVerweise`. CHANGELOG 0.4.0, Referenz R9, R14,
  R16, neu R17, §4.4.
- **Tests:** neu `OrdnerNichtStillK13Tests` (harter und weicher Verweis mit Löschen im selben
  Lauf und Entscheidungswechsel, weicher Verweis ins Leere, abgewähltes neues Ziel, Kette,
  fehlendes geteiltes Bild: schreiben, abgleichen, Verweis entfernt, YAML sonst geändert) und
  `OrdnerVorschauK13Tests` (Hinweis und Zähler folgen der Entscheidung, „Datei
  wiederhergestellt“); angepasst K11 `ausgewaehlterVerweisAufGeloeschtes` und Rundlauf
  `verweise` (neuer Grund). `xcb -scheme OrdnerAbgleichKit-Package -destination 'platform=macOS'
  test` → CoreKit 94 Tests in 15 Suiten, ViewKit 29 Tests in 4 Suiten grün; iOS-Build grün.
- **Grenzen:** Ein `enthaelt`-Ring, der erst durch eine Teilauswahl entsteht, sagt der Plan
  nicht voraus (Anwenden meldet dann „Plan veraltet“). Was die Domäne erst in `wendeAn`
  überspringt, kann das Kit nicht vorhersagen; es steht im Ergebnis als Hinweis.
- **Offen:** Sichtprüfung im Daily-Tracker (dort S14).

## 7 Abschluss

### 2026-12-22 · Abnahme · Durchsicht der Hauptsitzung

- A2/A3: `xcb -scheme OrdnerAbgleichKit-Package -destination 'platform=macOS' test` auf K13 (fe262b1):
  94 Core-Tests in 15 Suiten und 29 ViewKit-Tests in 4 Suiten bestanden.
- A5: Vorschau-UI im Daily-Tracker in vier Sichtprüfungen im Simulator gesehen (dort Log 2026-12-22).
- K1–K13 abgehakt; Version 0.4.0 getaggt.
- Offen (Daily-Tracker A15/A16, nur am Gerät): Verhalten bei echtem, großem Bestand. Kein
  dauerhafter Hash-Cache – Bilder werden bei jedem Plan neu gehasht.
