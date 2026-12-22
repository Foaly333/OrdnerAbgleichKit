---
titel: Ordner-Abgleich – Regeln und Anleitung
typ: referenz
status: gültig
stand: 2026-12-22
---

# Ordner-Abgleich – Regeln und Anleitung

Das Kit gleicht den Bestand einer App mit einem Ordner ab. Die App beschreibt ihren Bestand als
Dateien und liest Dateien zu Objekten zurück; alles andere — Vergleich, Plan, Schutz,
Papierkorb, Stand — macht das Kit. Dieses Dokument ist die eine Regelfassung; Code-Kommentare
verweisen hierher.

## 1 Begriffe

| Begriff | Bedeutung |
|---|---|
| **Ablage** | Wo die Dateien liegen: `OrdnerDateisystemAblage` (Ordner, koordinierte Datei-I/O) oder `OrdnerSpeicherAblage` (`[Pfad: Data]` im Speicher, für Tests und Vorschauen). |
| **Abbild** | Der Soll-Zustand des Ordners aus Sicht der App: `[relativer Pfad: OrdnerDateiInhalt]`, deterministisch. |
| **Objekt** | Eine Einheit des Bestands mit Kennung, Art, Titel, Hauptpfad, optionalem Elternobjekt, Dokument (Typ der App) und **allen** Dateien, die es ausmachen. |
| **Kennung** | `OrdnerKennung` — Text: UUID, Datum, `datei:<pfad>` … Eindeutig über den ganzen Bestand. |
| **Art** | `OrdnerArt` — offener String der App (`"tag"`, `"eintrag"`). `OrdnerArt.datei` für Dateien ohne Objekt. |
| **Kanon** | Kanonische Form eines Objekts (`OrdnerKanon`), Grundlage der Signaturen. |
| **Signatur „alles“ / „lesbar“** | SHA-256 über den Kanon: „alles“ umfasst auch Lesehilfen, die die App schreibt, aber nicht zurückliest; „lesbar“ nur, was das Einlesen übernimmt. |
| **Stand** | Je Ablage gemerkte Signaturen und Datei-Hashes des letzten Abgleichs, in Application Support (nicht im Ordner). |
| **Plan** | Was ein Abgleich täte: je Kennung eine Zeile mit Einordnung. |

## 2 Regeln

**R1 · Dreiwegevergleich.** Je Kennung werden App (A), Ordner (O) und Stand (S) verglichen
(`OrdnerEinordner.entscheide`, reine Funktion):

| Lage | Einordnung |
|---|---|
| nur A geändert (`A.alles ≠ S.alles`, `O.lesbar = S.lesbar`) | `hinaus(.geaendert)` |
| nur O geändert (`O.lesbar ≠ S.lesbar`) | `herein(.geaendert / .verschoben / .verschobenUndGeaendert)` |
| beide verschieden geändert | `konflikt` |
| beide gleich geändert | `unveraendert` |
| außen nur Lesehilfe geändert | `nichtUebernommen` — die App schreibt ihre Fassung zurück |
| fehlt in O, S kennt es | `aussenGeloescht` |
| fehlt in A, S kennt es | `inAppGeloescht` |
| nur in A / nur in O (ohne Stand) | `hinaus(.neu)` / `herein(.neu)` |
| gleich, aber anderer Pfad | `hinaus(.umbenennen)` |
| nicht lesbar | `abgelehnt(grund:)` — **nie** als gelöscht |

„Verschoben“ heißt: anderes Elternobjekt, Inhalt gleich (das Kit trennt die Lage vom Inhalt).

**R2 · Ohne Entscheidung unangetastet.** Konflikte, Löschungen, Abgelehntes und nicht
ausgewählte `herein`-Zeilen bleiben in App **und** Ordner, wie sie sind, und behalten ihren
Stand-Eintrag. Entscheidungen: `appBehalten`, `ordnerUebernehmen` (Konflikt);
`inAppLoeschen`, `wiederHinausschreiben` (außen gelöscht); `imOrdnerEntfernen`,
`wiederEinlesen` (in der App gelöscht). Es gilt nur, was die Zeile anbietet
(`OrdnerEntscheidung.moeglich`).

**R3 · Im Ordner wird nie endgültig gelöscht.** Entfernte und überschriebene Fassungen wandern
nach `<papierkorb>/<JJJJ-MM-TT_HHMMSS>/<pfad>` (Standard `.papierkorb`, wird beim Lesen
übergangen). Ausnahme: Ordner, die die App ausdrücklich als ihre eigenen erklärt
(`appVerwalteteOrdner`).

**R4 · Hash vor jedem Eingriff.** Eine Datei wird nur überschrieben, wenn ihr Inhalt noch dem
beim Planen gelesenen entspricht, und nur entfernt, wenn sie noch den erwarteten Hash hat.
Sonst bleibt sie liegen, das Ergebnis nennt sie, und ihr Objekt behält seinen Stand-Eintrag.

**R5 · Plan veraltet.** `wendeAn` rechnet den Plan neu; weicht er von dem gezeigten ab, wird
nichts angewendet (`OrdnerAbgleichFehler.planVeraltet`).

**R6 · Massenlöschung und Neubeginn.** Fehlen im Ordner mehr als die Hälfte der im Stand
bekannten Objekte, mindestens `mindestLoeschungen` (Standard 20), trägt der Plan eine Warnung,
und „In der App löschen“ braucht `massenLoeschungBestaetigt`. Ist der Ordner leer (kein Objekt,
nichts Abgelehntes, nichts Unzugeordnetes), wird der Stand verworfen (beiseitegelegt) und alles
neu hinausgeschrieben.

**R7 · Einlesen ist eine Transaktion.** `OrdnerAbgleichDomaene.wendeAn` übernimmt und löscht
alles oder nichts. Scheitert es, ist der Bestand unverändert und der Ordner unberührt.

**R8 · Gemeinsame Dateien.** Gehört eine Datei mehreren Objekten und ist eines davon
unangetastet (R2), bleibt die ganze Datei unverändert; die anderen gelten als blockiert und
behalten ihren Stand-Eintrag.

Liegt die gemeinsame Datei schon mit genau dem Inhalt im Ordner, den die anderen Objekte
schreiben wollen, ist nichts zu tun, und sie gelten **nicht** als blockiert.

**R9 · Verweise.** Das Kit lehnt Ordner-Objekte ab, deren Verweis oder Elternobjekt ins Leere
oder auf eine falsche Art zeigt, die ihre Art wechseln oder sich über `enthaelt` selbst
enthalten; ebenso jede Kennung, die mehrfach vorkommt (auch als innere Kennung). Beim Anwenden
wird ein Objekt übersprungen, das auf ein nicht ausgewähltes neues Objekt verweist.
Ein Verweis ist **hart** (Standard) oder **weich** (`OrdnerVerweisAngabe.weich`). Ein weicher
Verweis auf ein Ziel, das es nirgends gibt oder das im selben Lauf gelöscht wird, macht nichts
ungültig: Die Domäne geht in `wendeAn` damit um (z. B. fällt der Abschnitt eines gelöschten
Eintrags weg, ein Verweiswert steht danach als „verwaist“). Auf ein Ziel falscher Art, ein
abgelehntes oder ein nicht ausgewähltes neues Ziel wirkt auch ein weicher Verweis hart. Weich
ist, was die Domäne ohne Ziel sinnvoll übernehmen kann; Elternobjekte sind immer hart.
Meldungen: Ein Ziel, das es weder im Ordner noch in der App gibt, heißt „<Stelle>: verweist auf
<Kennung>, das es weder im Ordner noch in der App gibt.“; ein Ziel, das im Ordner liegt, aber
abgelehnt ist, „<Stelle>: hängt am abgelehnten Objekt <Art> „<Titel>“.“ (Folge-Ablehnung, R14).
Alle eigenständigen Gründe eines Objekts werden gesammelt (Verweisprüfung des Kits, Vorprüfung
der App, Art), nicht nur der erste.

**R10 · Manifest.** Das Kit schreibt `ordner.yaml` (`formatVersion`). Ist sie im Ordner höher als
die der App, bricht der Abgleich ab. Der Leser der App sieht das Manifest nicht. Zusatzfelder
der App (`OrdnerAbgleichKonfiguration.manifestZusatz`, z. B. `app`, `schema`) stehen
sortiert nach `formatVersion`; sie sind rein informativ, werden beim Lesen übergangen (wie
jedes fremde Feld) und gehen in keine Signatur ein.

**R11 · Große Dateien bleiben auf der Platte.** Inhalte ab `grosseDateiAb` (Standard 1 MiB)
liest das Kit nur als Hash (gestreamt) und Datei-URL; die App liefert Binärdaten im Abbild träge
(Hash + Lader). Geladen wird erst, wenn wirklich geschrieben oder eingelesen wird. Unveränderte
Dateien werden nie geladen.

**R12 · Geteilte Dateien.** Eine Datei darf zu mehreren Objekten gehören (z. B. ein
inhaltsadressiertes Bild `bilder/<hash>.<ext>`, das jedes verweisende Objekt unter seinen
Dateien nennt). Entfernt (in den Papierkorb) wird sie erst, wenn **kein** Objekt des neuen
Abbilds sie mehr nennt — Referenzzählung über alle Objekte, auch unangetastete und
blockierte — und sie nicht zu einem unangetasteten Objekt im Ordner gehört (R2, R8). Das gilt
für alte Pfade, für „Im Ordner entfernen“ und für Dateien, die die App laut Stand für ein
Objekt geschrieben hat und die nach einem Einlesen keiner mehr nennt (etwa die alte Fassung
eines außen ersetzten Bildes); Letztere nur mit dem Hash aus dem Stand (R4), sonst bleiben sie
als „nicht zugeordnet“ liegen. Der Stand führt die Datei bei jedem Objekt, das sie nennt.

**R13 · Vorprüfung gegen den Bestand.** Regeln, die den Bestand der App brauchen (der Leser
`lies` kennt ihn nicht), prüft die App in `pruefeVorab(_:)` — beim Planen, nach dem Einordnen
und den Prüfungen des Kits, also **in der Vorschau** statt erst als „übersprungen“ im
Ergebnis. Die App bekommt, was ein Anwenden am Bestand ändern könnte, und liefert je Kennung
einen Grund:

| Zeile | Wirkung einer Ablehnung |
|---|---|
| `herein` (neu, geändert, verschoben) | `abgelehnt(grund:)`; was über Lage oder Verweis an einem so abgelehnten neuen Objekt hängt, fällt mit (R9). Unangetastet in App und Ordner (R2). |
| `konflikt` | bleibt Konflikt; „Ordner übernehmen“ wird nicht angeboten, „App behalten“ bleibt. |
| `aussenGeloescht` | „In der App löschen“ wird nicht angeboten, „Wieder hinausschreiben“ bleibt. |
| `inAppGeloescht` | „Wieder einlesen“ wird nicht angeboten, „Im Ordner entfernen“ bleibt. |

Gesperrte Entscheidungen tragen den Grund in `OrdnerPlanZeile.sperrGrund`; ohne Entscheidung
bleibt die Zeile unangetastet (R2). `wendeAn` rechnet den Plan samt Vorprüfung neu; urteilt die
App jetzt anders (der Bestand hat sich seit der Vorschau geändert), ist der Plan veraltet (R5).
Die Vorprüfung bekommt auch abgelehnte neue oder geänderte Ordnerfassungen (`.abgelehnt`-Zeilen,
deren Objekt der Leser lesen konnte), damit ihr Grund neben dem des Kits steht.
Hängt eine Ablehnung nur an einer anderen (z. B. ein Eintrag an seiner abgelehnten
Kategorie), liefert die App sie über `pruefeVorabMitFolgen(_:)` als
`OrdnerVorabGrund(grund, folgeVon: [ursache])`; die Zeile steht dann als Folge-Ablehnung (R14,
Untergruppe „Als Folge abgelehnt“). Eine eigene Ablehnung derselben Zeile hat Vorrang.

**R14 · Nur was wirklich hereinkäme, wird geprüft.** Eine Ordnerfassung, die seit dem letzten
Abgleich **unverändert** ist (alle Dateien des Objekts — Pfad, `bereich` — gleichen exakt den
Hashes im Stand, in beide Richtungen), wird nicht eingelesen. Lehnt der Leser sie ab (etwa weil
ein Verweisziel im Ordner fehlt), gilt sie trotzdem als „Ordner = Stand“: Sie blockiert weder
Einordnung noch Hinausschreiben, und eine geänderte App-Fassung wird ganz normal hinaus
geschrieben (`hinaus`), auch im selben Lauf wie das Löschen ihres Verweisziels und bei „In
Ordner schreiben“. Teilen sich mehrere Kennungen einen abgelehnten Bereich, gilt das nur, wenn
**alle** unverändert sind. Ist die App-Fassung gelöscht, ist „Im Ordner entfernen“ möglich,
„Wieder einlesen“ gesperrt (`sperrGrund` = Grund des Lesers). Eine außen geänderte, abgelehnte
Fassung bleibt abgelehnt und geschützt (R2, R4).

**Fehlende Dateien.** „Gleich dem Stand“ heißt: Die Hauptdatei ist vorhanden und gleicht dem
Stand, jede weitere Datei des Objekts gleicht ihm **oder fehlt**. Fehlt eine Datei (etwa ein
außen gelöschtes Bild unter `bilder/`), die die App für das Objekt noch hat, ist das keine
Ablehnung: Die Zeile steht als `hinaus(.wiederherstellen)` mit
`OrdnerPlanZeile.wiederherzustellen` („Datei wiederhergestellt“), und „In Ordner schreiben“
bzw. der Abgleich schreiben die Datei zurück — auch wenn ein anderes, außen geändertes und
abgelehntes Objekt sie ebenfalls nennt (R8: eine fehlende Datei zu schreiben ändert nichts,
was dieses Objekt im Ordner hat). Ist die Hauptdatei außen geändert und nennt die fehlende
Datei weiter, bleibt sie abgelehnt; der Grund des Lesers nennt dann den Ausweg (Datei
zurücklegen, den Verweis entfernen oder die übrige Änderung zurücknehmen).

Folge-Ablehnungen: Ein Objekt, das **nur** abgelehnt ist, weil es an einem abgelehnten
**neuen** Objekt hängt (Lage oder Verweis), trägt `OrdnerPlanZeile.folgeVon` (Kennungen der
Ursachen) und `istFolgeAblehnung`; die Vorschau zeigt solche Zeilen als eingeklappte
Untergruppe hinter den ursächlichen. Ein Verweis auf ein abgelehntes **geändertes** Objekt
bleibt gültig (es ist in der App bekannt). Leser der App können `OrdnerAbgelehnt.folgeVon`
selbst setzen, wenn sie eine Datei nur wegen eines anderen abgelehnten Eintrags ablehnen.

Verwaiste Dateien: `nichtZugeordnet` (Hinweis „bleibt liegen“) nennt nur Dateien, die kein
gelesenes oder abgelehntes Objekt im Ordner, kein Objekt der App und kein Stand-Eintrag einer
unveränderten Fassung nennt — dieselbe Referenzzählung wie R12.

**R15 · YAML-Ausgabe.** `OrdnerYAML.kodiere` und `OrdnerYAML.serialisiere(_:)` (für Apps, die
Knotenbäume bauen) schreiben Zeichen außerhalb der BMP (Emoji wie 👥) als UTF-8, nicht als
`"\U0001F465"`, und setzen Texte, die ein YAML-1.1- oder -1.2-Leser als Zahl, Wahrheitswert,
Uhrzeit, Datum oder `null` läse (`00:00`, `12:30`, `1:30`, `yes`, `no`, `on`, `y`, `~`,
`1_000`, `0x1f`, `2026-12-22` …), in einfache Anführungszeichen
(`OrdnerYAML.brauchtAnfuehrungszeichen(_:)`).

**R16 · Folgewirkungen stehen im selben Lauf im Ordner.** Nach dem Einlesen und Löschen baut
die Engine ein frisches Abbild und schreibt **jedes** Objekt hinaus, das nicht unangetastet
bleibt (R2) — nicht nur die Zeilen des Plans. Was sich in der App erst durch das Anwenden
geändert hat (Verweise auf Gelöschtes entfernt, Lesehilfen mit neuem Titel, Abschnitte eines
gelöschten Eintrags weg), steht danach im Ordner, sofern dessen Fassung dem Stand entspricht;
der Stand trägt die neuen Signaturen, ein zweiter Plan ist leer, soweit keine offenen Zeilen
(unentschieden, abgewählt, abgelehnt) übrig sind. Außen Geändertes, das nicht eingelesen wurde,
bleibt unberührt (R2, R4). Zwei Folgen im Einzelnen:

- Eine ausgewählte Ordnerfassung, die **hart** auf ein Objekt verweist, das im selben Lauf
  gelöscht wird, wird übersprungen und bleibt unangetastet — die Vorschau kündigt das an der
  Zeile an (R17). Die App hat ihre eigene Fassung als Folgewirkung womöglich schon geändert;
  nach dem Korrigieren außen ist das dann ein Konflikt. Ein **weicher** Verweis hält die
  Fassung nicht auf (R9).
- Ein Objekt, das danach weder im Abbild noch im Ordner steht (außen gelöscht und in der App
  gelöscht, auch als Folgewirkung ohne eigene Entscheidung), hinterlässt keine Dateien: Was die
  App laut Stand für es geschrieben hat und außerhalb seines Ordners liegt (geteilte Bilder),
  wandert in den Papierkorb, wenn kein Objekt es mehr nennt und der Hash dem Stand entspricht
  (R4, R12). Abgelehnte Zeilen sind ausgenommen.

**R17 · Nichts wird still übersprungen.** Jede Zeile, die die Vorschau als „wird übernommen“
zeigt, wird übernommen — oder das Ergebnis nennt sie mit Grund, und die Vorschau hat es
vorher an der Zeile gesagt:

- Hängt eine Zeile hart an einem Objekt, das bei den **aktuell gewählten** Entscheidungen
  gelöscht wird, oder an einem neuen Objekt, das nicht übernommen wird (abgewählt, selbst
  nicht übernehmbar — als Fixpunkt), zeigt die Vorschau „Wird nicht übernommen, solange …“
  (`OrdnerAbgleichPlan.nichtUebernommen(auswahl:entscheidungen:)`, Grundlage
  `OrdnerPlanZeile.haengtAn`). Der Hinweis verschwindet, sobald sich die Entscheidung ändert;
  „Anwenden (n)“ zählt die Zeile nicht. `wendeAn` überspringt genau diese Zeilen, mit demselben
  Grund unter `uebersprungen`.
- Findet die Verweisprüfung beim Einlesen eine Ablehnung, die der Plan nicht vorhergesagt hat,
  ist der Plan veraltet (R5) — es wird nichts angewendet.
- Überspringt die Domäne in `wendeAn` selbst etwas (ihr Rückfall für Regeln der Vorprüfung,
  R13), steht es unter `uebersprungen` und zusätzlich als Hinweis im Ergebnis. Was eine Domäne
  vorhersagen kann, gehört in `pruefeVorab`.

Für die App heißt das: Verweise, die sie über gespeicherte Kennungen statt über Beziehungen hält
und die nach einem Löschen ins Leere zeigen, schreibt sie so, dass ihr Leser sie nicht als
Verweis meldet (z. B. als „verwaist“ markiert) — sonst würde die Datei beim nächsten Ändern
abgelehnt.

## 3 So dockt eine App an

### 3.1 Paket einbinden

Remote-Paket `OrdnerAbgleichKit` (privates Repo, Regel „Up to Next Minor“ ab `0.1.0`);
`OrdnerAbgleichCoreKit` ans App-Target, für die fertige Oberfläche zusätzlich
`OrdnerAbgleichViewKit` (§4). Kein Code der App außerhalb der Andockstelle und der Einstiegsansicht
kennt das Kit.

### 3.2 Dateiformat festlegen

Vor dem Code: Welche Objekte, welche Pfade, welche Datei je Objekt, was ist Lesehilfe? Regeln,
die sich bewährt haben:

- Ein Ordner oder eine YAML-Datei je Objekt; der Name aus dem Titel
  (`OrdnerNamenVergabe.vergib(titel:kennung:endung:)` — bei Gleichnamigen mit Kürzel der
  Kennung), die Kennung **in** der Datei (`kennung:` / `uuid:`), nicht im Namen.
- Lage über die Ordnerstruktur (Elternobjekt aus dem umgebenden Ordner) oder ein Feld.
- Verweise als Kennung, gern mit Titel als Lesehilfe (`OrdnerVerweis` mit Kurz- und Langform).
- Binärdaten als eigene Dateien neben der YAML, nie Base64.
- Was die App nicht zurückliest (Lesehilfen, abgeleitete Werte), gehört in „alles“, nicht in
  „lesbar“.

### 3.3 Die Andockstelle

```swift
public protocol OrdnerAbgleichDomaene: AnyObject, Sendable {
    associatedtype Dokument: Sendable
    nonisolated var konfiguration: OrdnerAbgleichKonfiguration { get }
    nonisolated func darstellung(_ art: OrdnerArt) -> OrdnerArtDarstellung
    func abbild() async throws -> OrdnerAbbild                                     // MainActor
    nonisolated func lies(_ dateien: [String: OrdnerDateiInhalt], seite: OrdnerSeite) throws -> OrdnerLesung<Dokument>
    nonisolated func kanon(_ objekt: OrdnerObjekt<Dokument>, umfang: OrdnerKanonUmfang) -> OrdnerKanon
    nonisolated func verweise(_ objekt: OrdnerObjekt<Dokument>) -> [OrdnerVerweisAngabe]      // Standard: []
    nonisolated func innereKennungen(_ objekt: OrdnerObjekt<Dokument>) -> [OrdnerKennung]    // Standard: []
    nonisolated func differenz(alt: OrdnerObjekt<Dokument>?, neu: OrdnerObjekt<Dokument>,
                               titel: [OrdnerKennung: String]) -> OrdnerDifferenz             // Standard: aus dem Kanon
    func wendeAn(_ auftrag: OrdnerEinleseAuftrag<Dokument>) async throws -> OrdnerEinleseBericht  // MainActor
    func pruefeVorab(_ auftrag: OrdnerVorpruefAuftrag<Dokument>) async -> [OrdnerKennung: String] // MainActor, Standard: [:]
}
```

Die konforme Klasse ist `@MainActor` (Bestand, `ModelContext`). Alles mit `nonisolated` läuft
abseits des MainActors und darf keinen veränderlichen Zustand der Klasse lesen —
`konfiguration` als `nonisolated let`.

| Pflicht | Worauf achten |
|---|---|
| `abbild()` | Deterministisch. Gleicher Bestand → gleiche Bytes (sortieren!). Binärdaten träge: `OrdnerDateiInhalt(hash:groesse:laden:)` (Hash aus der Datenbank oder einmal berechnet) oder `OrdnerDateiInhalt(datei:hash:)`. Nicht Abbildbares als `hinweise`. |
| `lies(_:seite:)` | **Ein** Leser für Abbild und Ordner. Streng: Unlesbares nach `abgelehnt` mit Grund, Kennung (`OrdnerYAML.kennungNachsicht`), Art und `bereich` (alle Dateien des Objekts), damit es nicht als gelöscht gilt und seine Dateien geschützt sind. Fehlt die Kennung: `OrdnerKennung.vorlaeufig(fuer: pfad)` und `ohneKennung: true`. Fremde Dateien nach `nichtZugeordnet`. Große Inhalte nicht laden. |
| `kanon(_:umfang:)` | Titel und alle Felder des Dokuments selbst aufnehmen; Art und Eltern setzt das Kit. Reihenfolgen ohne Bedeutung als `.menge`, Dateien als `.inhalt(…)` (nur Hash). |
| `verweise(_:)` | Jede Kennung, auf die das Objekt zeigt, mit erlaubten Arten und Stelle; `enthaelt: true` für Enthalten-Beziehungen (Ringprüfung). |
| `wendeAn(_:)` | Transaktion (R7). Einlesen in Auftragsreihenfolge (Eltern zuerst), nur Geändertes setzen, für `ohneKennung` eine neue Kennung vergeben und in `vergebeneKennungen` melden; Verweise auf vorläufige Kennungen damit auflösen. Einzelnes Unübernehmbares → `uebersprungen[kennung] = grund`. Löschen über `auftrag.loeschen`, gelöschte Kennungen nach `geloescht`. |
| `differenz(alt:neu:titel:)` (optional) | Standard ist `OrdnerStandardDifferenz` über den lesbaren Kanon: je Feld der obersten Ebene die kanonische Form, Textfelder mit Zeilenumbruch als Textvergleich. Lesbarer wird es mit `OrdnerStandardDifferenz.differenz(alt:neu:altKanon:neuKanon:titel:anzeige:)`: je Feld `.wert("22:00–06:00")` (Zeitstempel, Dauer, Anzahl …), `.text(langtext)` (zeilenweiser Vergleich) oder `.ausblenden`; `nil` heißt Standard. Wer `OrdnerDifferenz` selbst baut: kurze Werte nach `felder`, Langtexte mit echten Zeilenumbrüchen nach `texte`. |
| `pruefeVorab(_:)` (optional) | Regeln, die den Bestand brauchen (R13): z. B. „die Art einer Kategorie ändert sich nicht, solange Einträge daran hängen“, „kein Verschieben in eine Kategorie anderer Form“, „keine Kategorie löschen, an der Einträge hängen“. `auftrag.einlesen` (herein, Konflikt, in der App gelöscht; Fassung im Ordner und in der App, Eltern zuerst), `auftrag.loeschen` (außen gelöscht), `auftrag.app`, `auftrag.ordner` zum Nachschlagen. Grund als verständlicher deutscher Satz. Nichts ändern, deterministisch bleiben. Dieselben Regeln in `wendeAn` als Rückfall (→ `uebersprungen`) schaden nicht. |
| `pruefeVorabMitFolgen(_:)` (optional) | Wie `pruefeVorab`, je Kennung `OrdnerVorabGrund(grund, folgeVon:)`: Ablehnungen, die nur an einer anderen hängen, nennen ihre Ursache (Folge-Ablehnung, R14). Ohne eigene Implementierung: `pruefeVorab` ohne Ursachen. |

### 3.4 Beispiel (aus der Testdomäne)

Vollständig in `Tests/OrdnerAbgleichTestHilfen/TestDomaene.swift`: Mappen,
Notizen mit Anhängen, Schlagworte in einer gemeinsamen Datei. Gekürzt:

```swift
@MainActor
final class NotizDomaene: OrdnerAbgleichDomaene {
    typealias Dokument = TestDokument            // enum: .mappe, .notiz(…), .schlagwort(name:)
    var zustand: TestZustand                     // in einer App: ModelContext
    nonisolated let konfiguration = OrdnerAbgleichKonfiguration()

    nonisolated func darstellung(_ art: OrdnerArt) -> OrdnerArtDarstellung {
        switch art {
        case "mappe": OrdnerArtDarstellung(bezeichnung: "Mappe", mehrzahl: "Mappen", symbol: "folder", rang: 0)
        case "notiz": OrdnerArtDarstellung(bezeichnung: "Notiz", mehrzahl: "Notizen", symbol: "note.text", rang: 1)
        case .datei: .datei
        default: .unbekannt(art)
        }
    }

    func abbild() async throws -> OrdnerAbbild {
        var dateien: [String: OrdnerDateiInhalt] = [:]
        var namen = OrdnerNamenVergabe()
        for (kennung, notiz) in zustand.notizen.sorted(by: { $0.key < $1.key }) {
            let basis = "ohne-mappe/" + namen.vergib(titel: notiz.titel, kennung: kennung, endung: ".notiz")
            dateien[basis + "/notiz.yaml"] = OrdnerDateiInhalt(try OrdnerYAML.kodiere(
                NotizDatei(kennung: kennung, titel: notiz.titel, text: notiz.text, siehe: nil)))
            for (name, daten) in notiz.anhaenge {           // träge
                dateien[basis + "/anhaenge/" + name] = OrdnerDateiInhalt(hash: OrdnerHash.hex(daten), groesse: daten.count) { daten }
            }
        }
        return OrdnerAbbild(dateien: dateien)
    }

    nonisolated func lies(_ dateien: [String: OrdnerDateiInhalt], seite: OrdnerSeite) throws -> OrdnerLesung<TestDokument> {
        var lesung = OrdnerLesung<TestDokument>()
        for (pfad, inhalt) in dateien where pfad.hasSuffix("/notiz.yaml") {
            let basis = OrdnerPfad.ordner(von: pfad)
            let teile = dateien.filter { $0.key.hasPrefix(basis + "/") }
            do {
                let datei = try OrdnerYAML.dekodiere(NotizDatei.self, aus: try inhalt.daten())
                let anhaenge = Dictionary(uniqueKeysWithValues: teile.filter { $0.key.hasPrefix(basis + "/anhaenge/") }
                    .map { (String($0.key.dropFirst(basis.count + 10)), $0.value) })
                lesung.objekte.append(OrdnerObjekt(
                    kennung: datei.kennung.map(OrdnerKennung.init) ?? .vorlaeufig(fuer: pfad),
                    art: "notiz", titel: datei.titel, pfad: pfad,
                    dokument: .notiz(TestNotizDokument(text: datei.text, siehe: datei.siehe ?? [], anhaenge: anhaenge)),
                    dateien: teile, ohneKennung: datei.kennung == nil))
            } catch {
                lesung.abgelehnt.append(OrdnerAbgelehnt(
                    pfad: pfad, grund: error.localizedDescription,
                    kennung: (try? inhalt.daten()).flatMap { OrdnerYAML.kennungNachsicht($0, kennungsFeld: "kennung") }.map(OrdnerKennung.init),
                    art: "notiz", bereich: OrdnerDateibereich(pfade: Set(teile.keys), ordner: [basis])))
            }
        }
        return lesung
    }

    nonisolated func kanon(_ objekt: OrdnerObjekt<TestDokument>, umfang: OrdnerKanonUmfang) -> OrdnerKanon {
        guard case .notiz(let n) = objekt.dokument else { return .objekt(["titel": .text(objekt.titel)]) }
        var felder: [String: OrdnerKanon] = [
            "titel": .text(objekt.titel), "text": .text(n.text),
            "siehe": .menge(n.siehe.map { .text($0.kennung) }),
            "anhaenge": .objekt(n.anhaenge.mapValues { .inhalt($0) }),
        ]
        if umfang == .alles {                         // Lesehilfe: nur geschrieben, nie gelesen
            felder["sieheTitel"] = .objekt(Dictionary(n.siehe.map { ($0.kennung, OrdnerKanon.optional($0.titel)) },
                                                      uniquingKeysWith: { a, _ in a }))
        }
        return .objekt(felder)
    }

    nonisolated func verweise(_ objekt: OrdnerObjekt<TestDokument>) -> [OrdnerVerweisAngabe] {
        guard case .notiz(let n) = objekt.dokument else { return [] }
        return n.siehe.map { OrdnerVerweisAngabe(ziel: OrdnerKennung($0.kennung), arten: ["notiz"], stelle: "siehe") }
    }

    func wendeAn(_ auftrag: OrdnerEinleseAuftrag<TestDokument>) async throws -> OrdnerEinleseBericht {
        var neu = zustand                             // Transaktion: erst am Ende übernehmen
        var bericht = OrdnerEinleseBericht()
        for zeile in auftrag.einlesen {
            let o = zeile.ordner
            if o.ohneKennung { bericht.vergebeneKennungen[o.kennung] = OrdnerKennung(UUID()) }
            let kennung = (bericht.vergebeneKennungen[o.kennung] ?? o.kennung).text
            guard case .notiz(let n) = o.dokument else { continue }
            neu.notizen[kennung] = TestNotiz(titel: o.titel, text: n.text,
                                             anhaenge: try n.anhaenge.mapValues { try $0.daten() })
        }
        for zeile in auftrag.loeschen {
            neu.notizen[zeile.app.kennung.text] = nil
            bericht.geloescht.insert(zeile.app.kennung)
        }
        zustand = neu                                 // SwiftData: ein save(), bei Fehler rollback()
        return bericht
    }
}
```

### 3.5 Die Engine im ViewModel

```swift
let engine = OrdnerAbgleichEngine(domaene: domaene)            // Stand: Application Support/OrdnerAbgleich
let zugriff = OrdnerZugriff()                                   // Bookmark in UserDefaults
try zugriff.merkeOrdner(urlAusFileImporter)                     // einmal
let ergebnis = try await zugriff.mitZugriff { ordner in         // Scope wird gestartet und beendet
    let plan = try await engine.plane(in: ordner.ablage)
    // … Vorschau zeigen, Auswahl und Entscheidungen sammeln …
    return try await engine.wendeAn(plan: plan, auswahl: auswahl, entscheidungen: entscheidungen,
                                    in: ordner.ablage) { fortschritt in /* Anzeige */ }
}
```

- „In Ordner schreiben“: `engine.schreibe(in:)` — schreibt nur, was der Plan nicht schützt.
- „Neu beginnen…“: `engine.verwirfStand(fuer:)`; danach ist jede Abweichung ein Konflikt.
- Fehler sind `OrdnerAbgleichFehler` mit deutscher `errorDescription`.
- Ergebnis: `OrdnerAnwendeErgebnis` (eingelesen, hinausgeschrieben, Papierkorb, offene
  Konflikte und Löschungen, Hinweise).

### 3.6 Testen

Die App testet ihre Andockstelle gegen `OrdnerSpeicherAblage` (schnell, ohne Platte) und einen
temporären Ordner, mit `OrdnerAbgleichStandStore(verzeichnis:)` in einem Temp-Verzeichnis.
Mindestens: Abbild → Leser ergibt `alleUnveraendert`; außen geändert → herein → eingelesen →
unverändert; fehlende Kennung wird vergeben und zurückgeschrieben; fehlerhafte Datei wird
abgelehnt. Vorlage: `Tests/OrdnerAbgleichCoreKitTests/OrdnerRundlaufTests.swift`; die Vorschau-UI prüft `Tests/OrdnerAbgleichViewKitTests/`.

### 3.7 Große Bestände

- Zehntausende Dateien sind kein Problem für den Vergleich; Zeit kosten das Abbild (MainActor)
  und das Hashen großer Ordnerdateien. Jeder Plan hasht große Dateien im Ordner neu (kein
  Hash-Cache im Stand).
- Binärdaten im Abbild immer träge; den Hash möglichst gespeichert vorhalten statt bei jedem
  Abbild neu zu rechnen.
- `grosseDateiAb` senken, wenn viele mittelgroße Dateien vorkommen.

## 4 Vorschau-UI einbetten

`OrdnerAbgleichViewKit` bringt die ganze Oberfläche mit: Ordner wählen, wechseln und vergessen,
„Abgleichen…“ mit Vorschau, „In Ordner schreiben“, „Neu beginnen…“, Fortschritt, Fehler (die
deutschen Meldungen des CoreKits) und das Ergebnis des letzten Laufs. Die App braucht nur ihre
Andockstelle (§3.3). Öffentlich sind allein `OrdnerAbgleichAnsicht` und `OrdnerAbgleichViewModel`.

### 4.1 Eine Zeile

```swift
import OrdnerAbgleichViewKit          // exportiert OrdnerAbgleichCoreKit mit

NavigationLink("Ordner-Abgleich") {
    OrdnerAbgleichAnsicht(domaene: meineDomaene)
}
```

Die Ansicht ist eine `Form` für einen `NavigationStack`; die Vorschau erscheint als Sheet mit
eigenem `NavigationStack`. Die Initialisierer:

```swift
// Ordner per Dateiauswahl, gemerkt als Bookmark (Standard: UserDefaults).
OrdnerAbgleichAnsicht(domaene:, zugriff: OrdnerZugriff(), standStore: OrdnerAbgleichStandStore(), erklaerung: nil)
// Fester Ordner ohne Dateiauswahl (Prüfung im Simulator, Vorschauen); fehlt er, wird er angelegt.
OrdnerAbgleichAnsicht(domaene:, festerOrdner: URL, standStore: OrdnerAbgleichStandStore(), erklaerung: nil)
// Ein ViewModel, das die App selbst hält (mehrere Stellen, ein Zustand).
OrdnerAbgleichAnsicht(viewModel: OrdnerAbgleichViewModel, erklaerung: nil)
```

`erklaerung` ersetzt den Fußtext unter „Ordner“ (was die App in den Ordner schreibt).
`OrdnerAbgleichViewModel` hat dieselben Initialisierer (ohne `erklaerung`), dazu
`init(domaene:ablage:standStore:)` für eine `OrdnerSpeicherAblage` in SwiftUI-Vorschauen, sowie
`statusZeile` (eine Zeile für eine Schnellaktion), `laeuft` und `aktualisiere()`.

Die macOS-App braucht die Berechtigungen aus `OrdnerZugriff` (Bookmark mit Security Scope und
„user-selected read-write“).

### 4.2 Prüfung im Simulator ohne Dateiauswahl

Der Dateidialog lässt sich im Simulator schlecht bedienen. Die App bietet dafür in DEBUG einen
festen Ordner an, z. B. über ein Startargument:

```swift
#if DEBUG
if ProcessInfo.processInfo.arguments.contains("-ordnerAbgleichFest") {
    let ordner = URL.documentsDirectory.appending(path: "Abgleich", directoryHint: .isDirectory)
    return OrdnerAbgleichAnsicht(domaene: domaene, festerOrdner: ordner)
}
#endif
return OrdnerAbgleichAnsicht(domaene: domaene)
```

„Außen“ ändert der Prüfer dann im Container der App (`xcrun simctl get_app_container booted
<bundle-id> data` → `Documents/Abgleich`).

### 4.3 Was die Vorschau zeigt

- **Gruppen** in dieser Reihenfolge, jede einklappbar, mit Anzahl: Neu im Ordner, Im Ordner
  geändert, Im Ordner verschoben (je mit Haken, „Alle“/„Keine“), Konflikte, Außen gelöscht, In
  der App gelöscht (je mit Entscheidungsmenü und „Alle entscheiden“), Abgelehnt (mit Grund),
  Wird hinausgeschrieben (ab 50 Zeilen nur Zähler je Art, Liste aufklappbar), Nicht übernommen.
  In „Abgelehnt“ stehen ursächliche Ablehnungen zuerst; Folge-Ablehnungen (R14) bilden eine
  eingeklappte Untergruppe „Als Folge abgelehnt (n)“, der Zähler lautet dann „u + n als Folge“.
  Gruppen mit mehr als 500 Zeilen beginnen eingeklappt; Zuordnung und Zähler rechnet das
  ViewModel einmal je Plan, die Listen sind lazy.
- **Zeile:** Symbol und Bezeichnung aus `darstellung(_:)`, Titel, Pfad in Kurzform, Status und
  Kurzfassung der Differenz. Ohne Entscheidung steht an der Zeile „Ohne Entscheidung: bleibt
  unangetastet“ (R2). Sperrt die Vorprüfung der App eine Entscheidung (R13), fehlt sie im Menü,
  und an der Zeile steht „„<Entscheidung>“ ist nicht möglich: <Grund>“.
- **Einstieg:** Erscheint die Einstiegsansicht, liest sie Ordner und Stand neu; eine Meldung
  „stimmen überein“ eines früheren Abgleichs entfällt (sie trägt „Geprüft um …“). Nach einem
  Lauf ohne Abweichung wird der Status ebenfalls neu gelesen.
- **Texte** mit Anzahl stehen in Einzahl und Mehrzahl richtig („1 Objekt, das …“, „1 Datei …
  bleibt liegen“).
- **Kopf:** Zähler je Gruppe, Stand, Neubeginn-Hinweis (R6), Massenlösch-Warnung (R6) in Rot.
  Bei der Warnung ist „Alle: In der App löschen“ gesperrt, und jedes einzelne „In der App
  löschen“ braucht eine zweite Bestätigung.
- **Detail:** Entscheidung mit Erklärung (und Sperrgrund, R13), alle Pfade, Kennung, Hinweise, Grund einer Ablehnung,
  Felder alt → neu, Listen, Texte zeilenweise verglichen (lange Vergleiche gekürzt, „Ganzen Text
  anzeigen“).
- **Fußleiste:** Zusammenfassung dessen, was passieren wird, und „Anwenden (n)“ bzw.
  „Hinausschreiben“. Unwiderrufliches (Löschen, Papierkorb, Überschreiben, Ersetzen) wird vorher
  in einer Bestätigung aufgezählt. Meldet die Engine „Plan veraltet“ (R5), steht die Meldung in
  der Fußleiste und der Knopf heißt „Neu berechnen“; Auswahl und Entscheidungen bleiben, soweit
  die Zeilen sie weiter anbieten.

### 4.4 Bedienelemente für Prüfer (`accessibilityIdentifier`)

| Identifier | Element |
|---|---|
| `ordnerAbgleich.pfad` | gewählter Ordner bzw. „Kein Ordner gewählt.“ |
| `ordnerAbgleich.festerOrdner` | Hinweis „Fest vorgegebener Ordner“ |
| `ordnerAbgleich.hinweisAppContainer` | Warnung: Ordner liegt im Container der App |
| `ordnerAbgleich.nichtErreichbar` | gemerkter Ordner nicht erreichbar |
| `ordnerAbgleich.waehlen` | „Ordner wählen…“ / „Anderen Ordner wählen…“ |
| `ordnerAbgleich.vergessen`, `ordnerAbgleich.vergessen.bestaetigen` | „Ordner vergessen“ und Bestätigung |
| `ordnerAbgleich.abgleichen` | „Abgleichen…“ |
| `ordnerAbgleich.schreiben` | „In Ordner schreiben“ |
| `ordnerAbgleich.fortschritt`, `ordnerAbgleich.fortschrittText` | Fortschritt (Kreisel, Text mit Balken) |
| `ordnerAbgleich.nichtsAbzugleichen` | Meldung „nichts abzugleichen“ |
| `ordnerAbgleich.stand` | gemerkter Stand |
| `ordnerAbgleich.neuBeginnen`, `ordnerAbgleich.neuBeginnen.bestaetigen` | „Neu beginnen…“ und „Stand verwerfen“ |
| `ordnerAbgleich.fehler` | Fehlermeldung |
| `ordnerAbgleich.zeitpunkt` | Zeitpunkt des letzten Laufs |
| `ordnerAbgleich.geschrieben`, `.unveraendert`, `.verschoben`, `.papierkorb`, `.nichtGeschrieben`, `.ueberzaehlig`, `.unangetastet` | Ergebnis „In Ordner schreiben“ (Präfix `ordnerAbgleich.`) |
| `ordnerAbgleich.ergebnis.neu`, `.geaendert`, `.verschoben`, `.hinaus`, `.altVerschoben`, `.geloescht`, `.papierkorb`, `.konflikteEntschieden`, `.loeschungenEntschieden`, `.uebersprungen`, `.nichtGeschrieben`, `.offen` | Ergebnis eines Abgleichs (Präfix `ordnerAbgleich.ergebnis.`) |
| `ordnerAbgleich.hinweis` | jede Hinweiszeile |
| `ordnerAbgleich.vorschau.abbrechen`, `ordnerAbgleich.vorschau.verwerfen` | „Abbrechen“ und „Verwerfen“ der Rückfrage |
| `ordnerAbgleich.vorschau.zaehler` | Zähler je Gruppe im Kopf |
| `ordnerAbgleich.vorschau.stand`, `.neubeginn`, `.loeschWarnung`, `.fehler` | Kopf der Vorschau (Präfix `ordnerAbgleich.vorschau.`) |
| `ordnerAbgleich.vorschau.gruppe.<gruppe>.kopf` | Gruppenkopf (Tippen klappt); `<gruppe>`: `hereinNeu`, `hereinGeaendert`, `hereinVerschoben`, `konflikte`, `aussenGeloescht`, `inAppGeloescht`, `abgelehnt`, `hinaus`, `nichtUebernommen` |
| `ordnerAbgleich.vorschau.gruppe.<gruppe>.hinweis` | Erklärung unter dem Kopf |
| `ordnerAbgleich.vorschau.gruppe.<gruppe>.alle`, `.keine` | Auswahl der ganzen Gruppe (nur „herein“) |
| `ordnerAbgleich.vorschau.gruppe.<gruppe>.sammel` | Menü „Alle entscheiden“; Einträge `….sammel.<entscheidung>` und `….sammel.offen` |
| `ordnerAbgleich.vorschau.gruppe.abgelehnt.folgen` | eingeklappte Untergruppe „Als Folge abgelehnt (n)“ (R14) |
| `ordnerAbgleich.vorschau.gruppe.hinaus.liste` | aufklappbare Liste „Alle n Objekte zeigen“ |
| `ordnerAbgleich.vorschau.zeile` | Zeile (öffnet das Detail; Label „<Art> „<Titel>“, <Status>…“) |
| `ordnerAbgleich.vorschau.zeile.haken` | Haken einer „herein“-Zeile (Wert „ausgewählt“/„nicht ausgewählt“) |
| `ordnerAbgleich.vorschau.zeile.entscheidung` | Entscheidungsmenü einer Zeile (Wert: gewählte Entscheidung oder „Offen lassen“) |
| `ordnerAbgleich.vorschau.zeile.offen` | „Ohne Entscheidung: bleibt unangetastet“ |
| `ordnerAbgleich.vorschau.zeile.gesperrt` | „„<Entscheidung>“ ist nicht möglich: <Grund>“ (R13) |
| `ordnerAbgleich.vorschau.zeile.nichtUebernommen` | „Wird nicht übernommen, solange …“ bei den aktuellen Entscheidungen (R17) |
| `ordnerAbgleich.vorschau.entscheidung.<entscheidung>`, `….entscheidung.offen` | Einträge des Entscheidungsmenüs; `<entscheidung>`: `appBehalten`, `ordnerUebernehmen`, `inAppLoeschen`, `wiederHinausschreiben`, `imOrdnerEntfernen`, `wiederEinlesen` |
| `ordnerAbgleich.vorschau.loeschBestaetigung.loeschen`, `….abbrechen` | zweite Bestätigung bei Massenlösch-Warnung |
| `ordnerAbgleich.vorschau.zusammenfassung` | Fußleiste: was beim Anwenden geschieht |
| `ordnerAbgleich.vorschau.fortschritt`, `ordnerAbgleich.vorschau.fehlerFuss` | Fußleiste: Fortschritt bzw. Fehler / „Plan veraltet“ |
| `ordnerAbgleich.vorschau.anwenden` | „Anwenden (n)“ / „Hinausschreiben“ |
| `ordnerAbgleich.vorschau.neuBerechnen` | „Neu berechnen“ nach „Plan veraltet“ |
| `ordnerAbgleich.vorschau.bestaetigung.anwenden`, `….abbrechen` | Bestätigung vor Unwiderruflichem |
| `ordnerAbgleich.vorschau.detail.kopf`, `.entscheidung`, `.gesperrt`, `.grund`, `.feld`, `.liste`, `.text`, `.mehr` | Detail einer Zeile (Präfix `ordnerAbgleich.vorschau.detail.`) |

## 5 Laufzeit messen

`OrdnerAbgleichEngine.messung` nimmt einen `OrdnerMessMelder`; `OrdnerMessSammler().melder`
sammelt die Dauer je Phase (`summeJePhase`, `bericht`). Eigene Schritte der App (Abbild
sammeln, Einlesen) misst sie mit `OrdnerMessen.miss("app.<schritt>", melder) { … }` in dieselbe
Sammlung. Jede Phase ist auch ein Signpost-Intervall „Phase“ (Subsystem `OrdnerAbgleichKit`)
für Instruments. Richtwert der Testdomäne (`OrdnerLaufzeitK12Tests`, Debug, macOS): 5.000
Notizen planen ≈ 16 s, anwenden ≈ 29 s; ein Abbild (`abbild`) ≈ 2 s. `wendeAn` rechnet bewusst
dreimal (Vorschau, Plan-veraltet-Prüfung R5, frisches Abbild nach dem Einlesen R16).
