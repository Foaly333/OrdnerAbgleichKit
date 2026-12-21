---
titel: Ordner-Abgleich – Regeln und Anleitung
typ: referenz
status: gültig
stand: 2026-12-21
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

**R9 · Verweise.** Das Kit lehnt Ordner-Objekte ab, deren Verweis oder Elternobjekt ins Leere
oder auf eine falsche Art zeigt, die ihre Art wechseln oder sich über `enthaelt` selbst
enthalten; ebenso jede Kennung, die mehrfach vorkommt (auch als innere Kennung). Beim Anwenden
wird ein Objekt übersprungen, das auf ein nicht ausgewähltes neues Objekt verweist.

**R10 · Manifest.** Das Kit schreibt `ordner.yaml` (`formatVersion`). Ist sie im Ordner höher als
die der App, bricht der Abgleich ab. Der Leser der App sieht das Manifest nicht.

**R11 · Große Dateien bleiben auf der Platte.** Inhalte ab `grosseDateiAb` (Standard 1 MiB)
liest das Kit nur als Hash (gestreamt) und Datei-URL; die App liefert Binärdaten im Abbild träge
(Hash + Lader). Geladen wird erst, wenn wirklich geschrieben oder eingelesen wird. Unveränderte
Dateien werden nie geladen.

## 3 So dockt eine App an

### 3.1 Paket einbinden

Remote-Paket `OrdnerAbgleichKit` (privates Repo, Regel „Up to Next Minor“ ab `0.1.0`);
`OrdnerAbgleichCoreKit` ans App-Target. Kein Code der App außerhalb der Andockstelle und des
ViewModels kennt das Kit.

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

### 3.4 Beispiel (aus der Testdomäne)

Vollständig in `Tests/OrdnerAbgleichCoreKitTests/Testdomaene/TestDomaene.swift`: Mappen,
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
abgelehnt. Vorlage: `Tests/OrdnerAbgleichCoreKitTests/OrdnerRundlaufTests.swift`.

### 3.7 Große Bestände

- Zehntausende Dateien sind kein Problem für den Vergleich; Zeit kosten das Abbild (MainActor)
  und das Hashen großer Ordnerdateien. Jeder Plan hasht große Dateien im Ordner neu (kein
  Hash-Cache im Stand).
- Binärdaten im Abbild immer träge; den Hash möglichst gespeichert vorhalten statt bei jedem
  Abbild neu zu rechnen.
- `grosseDateiAb` senken, wenn viele mittelgroße Dateien vorkommen.
