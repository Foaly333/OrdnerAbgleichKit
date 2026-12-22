//
//  OrdnerAbgleichDomaene.swift
//  OrdnerAbgleichCoreKit
//
//  Die Andockstelle (E4): Was eine App beisteuern muss, damit das Kit ihren Bestand
//  mit einem Ordner abgleicht. Das Kit kennt kein SwiftData und keinen Modelltyp.
//
//  Ablauf aus Sicht der App:
//  1. `abbild()` — Bestand → Dateien `[Pfad: Inhalt]`, deterministisch (MainActor).
//  2. `lies(_:seite:)` — Dateien → Objekte. Derselbe Leser liest das Abbild und den
//     Ordner, abseits des MainActors.
//  3. `kanon(_:umfang:)` — kanonische Form je Objekt für die Signaturen „alles“ und
//     „lesbar“.
//  4. `verweise(_:)` — Verweise je Objekt für die Verweisprüfung des Kits.
//  5. `differenz(alt:neu:titel:)` — für die Vorschau (Standard: feldweise aus dem Kanon).
//  6. `wendeAn(_:)` — Einlesen und Löschen in **einer** Transaktion (MainActor).
//  7. `darstellung(_:)` — Bezeichnung, Symbol und Rang je Art.
//  8. `pruefeVorab(_:)` — optional: Prüfungen gegen den Bestand schon beim Planen
//     (MainActor; Standard: nichts abzulehnen).
//

import Foundation

/// Die Fachlogik einer App für den Ordner-Abgleich.
///
/// Die konforme Klasse ist in der Regel `@MainActor` (wie alles in den Apps); die mit
/// `nonisolated` markierten Anforderungen laufen abseits des MainActors und dürfen
/// keinen veränderlichen Zustand der Klasse lesen.
public protocol OrdnerAbgleichDomaene: AnyObject, Sendable {
    /// Das dekodierte Dokument eines Objekts (z. B. ein Enum über die Dokumenttypen der App).
    associatedtype Dokument: Sendable

    /// Namen und Schwellen.
    nonisolated var konfiguration: OrdnerAbgleichKonfiguration { get }

    /// Darstellung einer Art. Für `OrdnerArt.datei` reicht `OrdnerArtDarstellung.datei`.
    nonisolated func darstellung(_ art: OrdnerArt) -> OrdnerArtDarstellung

    /// Der Soll-Zustand des Ordners, wie ihn der Bestand ergibt: relativer Pfad →
    /// Inhalt. Muss deterministisch sein (gleicher Bestand, gleiche Bytes). Große
    /// Inhalte (Bilder) träge als `OrdnerDateiInhalt(hash:laden:)` oder
    /// `OrdnerDateiInhalt(datei:hash:)` — dann liegen sie nie alle zugleich im Speicher.
    /// Die Manifestdatei setzt das Kit selbst hinzu.
    func abbild() async throws -> OrdnerAbbild

    /// Liest einen Dateibestand (Abbild oder Ordner) zu Objekten. Streng: Was nicht
    /// lesbar ist, kommt mit verständlichem Grund nach `abgelehnt` (mit Kennung, soweit
    /// ermittelbar, damit es nicht als „außen gelöscht“ gilt); der Rest bleibt
    /// verwertbar. Signaturen setzt das Kit. Große Inhalte nur über ihren Hash lesen.
    /// - Throws: nur, wenn gar nichts lesbar ist; dann bricht der Abgleich ab.
    nonisolated func lies(_ dateien: [String: OrdnerDateiInhalt], seite: OrdnerSeite) throws -> OrdnerLesung<Dokument>

    /// Kanonische Form des Dokuments (ohne Art und Eltern, die setzt das Kit hinzu).
    /// `.lesbar`: nur, was `wendeAn` übernimmt; `.alles`: dazu jede Lesehilfe, die das
    /// Abbild schreibt (Titel in Verweisen, Dateinamen). Reihenfolgen ohne Bedeutung
    /// sortieren (`OrdnerKanon.menge`), Dateien über ihren Hash (`OrdnerKanon.inhalt`).
    nonisolated func kanon(_ objekt: OrdnerObjekt<Dokument>, umfang: OrdnerKanonUmfang) -> OrdnerKanon

    /// Verweise des Objekts auf andere Objekte. Das Kit lehnt ab, was ins Leere oder
    /// auf die falsche Art zeigt oder sich selbst enthält. Standard: keine.
    nonisolated func verweise(_ objekt: OrdnerObjekt<Dokument>) -> [OrdnerVerweisAngabe]

    /// Kennungen von Bausteinen innerhalb des Dokuments (Untereinträge, Glieder …).
    /// Eine Kennung darf im ganzen Bestand nur einmal vorkommen — als Objekt oder als
    /// Baustein; sonst lehnt das Kit alle Träger ab. Standard: keine.
    nonisolated func innereKennungen(_ objekt: OrdnerObjekt<Dokument>) -> [OrdnerKennung]

    /// Differenz zweier Fassungen für die Vorschau (alt = App, neu = Ordner).
    /// Standard: `OrdnerStandardDifferenz` — feldweise aus dem lesbaren Kanon, Texte
    /// geänderter Dateien.
    /// - Parameter titel: Titel je Kennung (App, sonst Ordner), um Verweise lesbar zu machen.
    nonisolated func differenz(alt: OrdnerObjekt<Dokument>?, neu: OrdnerObjekt<Dokument>,
                               titel: [OrdnerKennung: String]) -> OrdnerDifferenz

    /// Übernimmt Objekte aus dem Ordner und löscht Objekte in der App — **in einer
    /// Transaktion**: Wirft die Methode, darf sich am Bestand nichts geändert haben.
    /// Geändert wird nur, was sich geändert hat. Objekte mit `ohneKennung` bekommen
    /// eine neue Kennung, die im Bericht steht. Ein Objekt, das sich nicht übernehmen
    /// lässt, kommt mit Grund nach `uebersprungen`, statt den Lauf abzubrechen.
    func wendeAn(_ auftrag: OrdnerEinleseAuftrag<Dokument>) async throws -> OrdnerEinleseBericht

    /// Vorprüfung gegen den Bestand, schon beim Planen (Referenz R13). Für Regeln, die
    /// der Leser (`lies`, abseits des MainActors) nicht prüfen kann, weil sie den Bestand
    /// brauchen — etwa „die Art einer Kategorie ändert sich nicht, solange Einträge daran
    /// hängen“. Was hier abgelehnt wird, zeigt die Vorschau, statt dass `wendeAn` es erst
    /// beim Anwenden überspringt.
    ///
    /// Die Engine ruft die Methode bei jedem `plane`, `schreibe` und `wendeAn` auf, nachdem
    /// die Zeilen eingeordnet und die Prüfungen des Kits gelaufen sind (MainActor, wie
    /// `abbild()`). Weicht das Ergebnis beim Anwenden von der Vorschau ab, ist der Plan
    /// veraltet (R5). Die Methode ändert nichts am Bestand und muss für denselben Bestand
    /// und Auftrag dasselbe liefern.
    ///
    /// Wirkung je Einordnung der Zeile:
    /// - `herein` (neu, geändert, verschoben): Die Zeile wird `abgelehnt(grund:)`; was
    ///   über Lage oder Verweis an einem so abgelehnten **neuen** Objekt hängt, fällt mit
    ///   (wie bei R9).
    /// - `konflikt`: bleibt Konflikt; „Ordner übernehmen“ wird nicht angeboten,
    ///   „App behalten“ bleibt.
    /// - `inAppGeloescht`: „Wieder einlesen“ wird nicht angeboten.
    /// - `aussenGeloescht`: „In der App löschen“ wird nicht angeboten.
    ///
    /// In den drei letzten Fällen trägt `OrdnerPlanZeile.sperrGrund` den Grund.
    /// Kennungen außerhalb des Auftrags übergeht die Engine.
    /// - Returns: Kennung (der Zeile) → Grund in verständlichem Deutsch; leer, wenn nichts
    ///   abzulehnen ist. Standard: leer.
    func pruefeVorab(_ auftrag: OrdnerVorpruefAuftrag<Dokument>) async -> [OrdnerKennung: String]

    /// Wie `pruefeVorab(_:)`, zusätzlich mit der Angabe, ob ein Grund nur eine **Folge**
    /// einer anderen Ablehnung ist (K12): Lehnt die App ein Objekt nur ab, weil sein
    /// Elternobjekt oder ein Verweisziel abgelehnt ist, trägt `OrdnerVorabGrund.folgeVon`
    /// diese Kennungen; die Vorschau zeigt die Zeile dann unter „Als Folge abgelehnt“.
    /// Die Engine ruft nur diese Methode; Standard: `pruefeVorab(_:)` ohne Folgen.
    func pruefeVorabMitFolgen(_ auftrag: OrdnerVorpruefAuftrag<Dokument>) async -> [OrdnerKennung: OrdnerVorabGrund]
}

/// Grund der Vorprüfung einer App (`pruefeVorabMitFolgen`, K12).
public nonisolated struct OrdnerVorabGrund: Sendable, Equatable {
    /// Grund in verständlichem Deutsch.
    public var grund: String
    /// Leer: eigener Grund. Sonst die Kennungen der abgelehnten Objekte, an denen diese
    /// Ablehnung nur hängt.
    public var folgeVon: [OrdnerKennung]

    /// Legt einen Grund an; ohne `folgeVon` ein eigener.
    public init(_ grund: String, folgeVon: [OrdnerKennung] = []) {
        self.grund = grund
        self.folgeVon = folgeVon
    }
}

extension OrdnerAbgleichDomaene {
    public func pruefeVorab(_ auftrag: OrdnerVorpruefAuftrag<Dokument>) async -> [OrdnerKennung: String] { [:] }

    public func pruefeVorabMitFolgen(_ auftrag: OrdnerVorpruefAuftrag<Dokument>) async
        -> [OrdnerKennung: OrdnerVorabGrund] {
        await pruefeVorab(auftrag).mapValues { OrdnerVorabGrund($0) }
    }

    public nonisolated func verweise(_ objekt: OrdnerObjekt<Dokument>) -> [OrdnerVerweisAngabe] { [] }

    public nonisolated func innereKennungen(_ objekt: OrdnerObjekt<Dokument>) -> [OrdnerKennung] { [] }

    public nonisolated func differenz(alt: OrdnerObjekt<Dokument>?, neu: OrdnerObjekt<Dokument>,
                                      titel: [OrdnerKennung: String]) -> OrdnerDifferenz {
        OrdnerStandardDifferenz.differenz(
            alt: alt, neu: neu,
            altKanon: alt.map { kanon($0, umfang: .lesbar) }, neuKanon: kanon(neu, umfang: .lesbar),
            titel: titel)
    }
}

// MARK: - Abbild

/// Soll-Zustand des Ordners.
public nonisolated struct OrdnerAbbild: Sendable {
    /// Relativer Pfad → Inhalt.
    public var dateien: [String: OrdnerDateiInhalt]
    /// Meldungen für Plan und Ergebnis (z. B. Objekte, die sich nicht abbilden ließen).
    public var hinweise: [String]

    public init(dateien: [String: OrdnerDateiInhalt] = [:], hinweise: [String] = []) {
        var normiert: [String: OrdnerDateiInhalt] = [:]
        for (pfad, inhalt) in dateien { normiert[pfad.precomposedStringWithCanonicalMapping] = inhalt }
        self.dateien = normiert
        self.hinweise = hinweise
    }
}

// MARK: - Einlesen

/// Ein Objekt, das die App übernehmen soll.
public nonisolated struct OrdnerEinleseZeile<Dokument: Sendable>: Sendable {
    /// Die Zeile des Plans (Einordnung: „herein“, Konflikt mit „Ordner übernehmen“ oder
    /// „in der App gelöscht“ mit „Wieder einlesen“).
    public var zeile: OrdnerPlanZeile
    /// Die Fassung im Ordner.
    public var ordner: OrdnerObjekt<Dokument>
    /// Die Fassung im Abbild der App, falls es sie gibt — zum Vergleich, damit nur
    /// Geändertes gesetzt wird.
    public var app: OrdnerObjekt<Dokument>?
}

/// Ein Objekt, das die App löschen soll („In der App löschen“).
public nonisolated struct OrdnerLoeschZeile<Dokument: Sendable>: Sendable {
    public var zeile: OrdnerPlanZeile
    /// Die Fassung im Abbild der App.
    public var app: OrdnerObjekt<Dokument>
}

/// Auftrag an `OrdnerAbgleichDomaene.wendeAn`.
public nonisolated struct OrdnerEinleseAuftrag<Dokument: Sendable>: Sendable {
    /// Zu übernehmende Objekte; Elternobjekte stehen vor ihren Kindern, sonst nach
    /// Rang der Art und Pfad.
    public var einlesen: [OrdnerEinleseZeile<Dokument>]
    /// Zu löschende Objekte; Kinder vor ihren Elternobjekten.
    public var loeschen: [OrdnerLoeschZeile<Dokument>]
    /// Alle Objekte der App (Abbild, gelesen) — zum Nachschlagen von Verweisen.
    public var app: [OrdnerKennung: OrdnerObjekt<Dokument>]
}

/// Auftrag an `OrdnerAbgleichDomaene.pruefeVorab`: alles, was ein Anwenden dieses Plans
/// am Bestand der App ändern könnte — gleich gebaut wie `OrdnerEinleseAuftrag`, damit die
/// App dieselben Regeln in `pruefeVorab` und `wendeAn` verwenden kann.
public nonisolated struct OrdnerVorpruefAuftrag<Dokument: Sendable>: Sendable {
    /// Objekte, die eingelesen werden könnten: Zeilen `herein` (neu, geändert, verschoben),
    /// `konflikt` (Entscheidung „Ordner übernehmen“) und `inAppGeloescht` („Wieder
    /// einlesen“) — mit der Fassung im Ordner und, falls vorhanden, der in der App. Welche
    /// es ist, sagt `zeile.einordnung`. Elternobjekte stehen vor ihren Kindern.
    public var einlesen: [OrdnerEinleseZeile<Dokument>]
    /// Objekte, die gelöscht werden könnten: Zeilen `aussenGeloescht`, die „In der App
    /// löschen“ anbieten. Kinder vor ihren Elternobjekten.
    public var loeschen: [OrdnerLoeschZeile<Dokument>]
    /// Alle Objekte der App (Abbild, gelesen).
    public var app: [OrdnerKennung: OrdnerObjekt<Dokument>]
    /// Alle verwertbaren Objekte des Ordners — zum Nachschlagen, etwa eines neuen
    /// Elternobjekts, das selbst erst eingelesen wird.
    public var ordner: [OrdnerKennung: OrdnerObjekt<Dokument>]
}

/// Was die App beim Einlesen getan hat.
public nonisolated struct OrdnerEinleseBericht: Sendable, Equatable {
    /// Vorläufige Kennung (`ohneKennung`) → von der App vergebene.
    public var vergebeneKennungen: [OrdnerKennung: OrdnerKennung]
    /// Nicht übernommene bzw. nicht gelöschte Objekte (Kennung im Plan) → Grund.
    public var uebersprungen: [OrdnerKennung: String]
    /// Tatsächlich gelöschte Objekte.
    public var geloescht: Set<OrdnerKennung>
    public var hinweise: [String]

    public init(vergebeneKennungen: [OrdnerKennung: OrdnerKennung] = [:], uebersprungen: [OrdnerKennung: String] = [:],
                geloescht: Set<OrdnerKennung> = [], hinweise: [String] = []) {
        self.vergebeneKennungen = vergebeneKennungen
        self.uebersprungen = uebersprungen
        self.geloescht = geloescht
        self.hinweise = hinweise
    }
}

// MARK: - Standard-Differenz

/// Wie die Vorschau ein Feld der Standard-Differenz zeigt
/// (`OrdnerStandardDifferenz.differenz(alt:neu:altKanon:neuKanon:titel:anzeige:)`).
public nonisolated enum OrdnerFeldAnzeige: Sendable, Equatable {
    /// Ein kurzer, lesbar formatierter Wert, z. B. „22:00–06:00“ oder „3 Bilder“.
    case wert(String)
    /// Ein Langtext mit echten Zeilenumbrüchen; die Vorschau vergleicht ihn zeilenweise
    /// und hebt geänderte Zeilen hervor.
    case text(String)
    /// Das Feld erscheint nicht in der Differenz.
    case ausblenden
}

/// Differenz aus dem lesbaren Kanon: je Feld der obersten Ebene alt/neu, dazu die
/// Lage und die Texte geänderter Dateien (UTF-8, im Speicher). Ein Textfeld mit
/// Zeilenumbruch erscheint als Textvergleich, nicht als Feld.
public nonisolated enum OrdnerStandardDifferenz {

    public static func differenz<D>(alt: OrdnerObjekt<D>?, neu: OrdnerObjekt<D>, altKanon: OrdnerKanon?,
                                    neuKanon: OrdnerKanon, titel: [OrdnerKennung: String]) -> OrdnerDifferenz {
        differenz(alt: alt, neu: neu, altKanon: altKanon, neuKanon: neuKanon, titel: titel) { _, _ in nil }
    }

    /// Wie oben, mit lesbarer Darstellung je Feld durch die App.
    /// - Parameter anzeige: Feldname (oberste Ebene des Kanons) und Wert → Darstellung;
    ///   `nil` heißt Standard (Text unverändert, mit Zeilenumbruch als Textvergleich, sonst
    ///   die kanonische Form). Sie wird nur für Felder gerufen, deren Kanon sich unterscheidet;
    ///   ist eine Seite `.text`, vergleicht die Vorschau beide Seiten als Text.
    public static func differenz<D>(alt: OrdnerObjekt<D>?, neu: OrdnerObjekt<D>, altKanon: OrdnerKanon?,
                                    neuKanon: OrdnerKanon, titel: [OrdnerKennung: String],
                                    anzeige: (_ feld: String, _ wert: OrdnerKanon) -> OrdnerFeldAnzeige?) -> OrdnerDifferenz {
        var differenz = OrdnerDifferenz()
        func lage(_ kennung: OrdnerKennung?) -> String? {
            guard let kennung else { return nil }
            if let t = titel[kennung], !t.isEmpty { return "„\(t)“ (\(kennung.text))" }
            return kennung.text
        }
        if alt?.eltern != neu.eltern {
            differenz.felder.append(OrdnerFeldAenderung(feld: "Lage", alt: lage(alt?.eltern), neu: lage(neu.eltern)))
        }
        if alt?.titel != neu.titel {
            differenz.felder.append(OrdnerFeldAenderung(feld: "Titel", alt: alt?.titel, neu: neu.titel))
        }
        let altFelder = felder(altKanon)
        let neuFelder = felder(neuKanon)
        func darstellung(_ name: String, _ wert: OrdnerKanon?) -> OrdnerFeldAnzeige? {
            guard let wert else { return nil }
            if let eigene = anzeige(name, wert) { return eigene }
            if case .text(let t) = wert, t.contains("\n") { return .text(t) }
            return .wert(text(wert))
        }
        for name in Set(altFelder.keys).union(neuFelder.keys).sorted() where altFelder[name] != neuFelder[name] {
            let a = darstellung(name, altFelder[name])
            let n = darstellung(name, neuFelder[name])
            if a == .ausblenden || n == .ausblenden { continue }
            func roh(_ d: OrdnerFeldAnzeige?) -> String? {
                switch d {
                case .wert(let w)?, .text(let w)?: w
                default: nil
                }
            }
            let istText = { (d: OrdnerFeldAnzeige?) in if case .text = d { true } else { false } }
            if istText(a) || istText(n) {
                differenz.texte.append(OrdnerTextAenderung(bezeichnung: name, alt: roh(a), neu: roh(n)))
            } else {
                differenz.felder.append(OrdnerFeldAenderung(feld: name, alt: roh(a), neu: roh(n)))
            }
        }
        func relativ<X>(_ objekt: OrdnerObjekt<X>?) -> [String: OrdnerDateiInhalt] {
            guard let objekt else { return [:] }
            var ergebnis: [String: OrdnerDateiInhalt] = [:]
            let basis = objekt.basis
            for (pfad, inhalt) in objekt.dateien where pfad != objekt.pfad {
                let name = !basis.isEmpty && pfad.hasPrefix(basis + "/") ? String(pfad.dropFirst(basis.count + 1)) : pfad
                ergebnis[name] = inhalt
            }
            return ergebnis
        }
        let altDateien = relativ(alt)
        let neuDateien = relativ(neu)
        for name in Set(altDateien.keys).union(neuDateien.keys).sorted() {
            let a = altDateien[name]
            let n = neuDateien[name]
            guard a?.hash != n?.hash else { continue }
            let istText = (a == nil || a?.text != nil) && (n == nil || n?.text != nil)
            if istText {
                differenz.texte.append(OrdnerTextAenderung(bezeichnung: name, alt: a?.text, neu: n?.text))
            } else {
                differenz.felder.append(OrdnerFeldAenderung(feld: name, alt: a.map { "Datei \($0.description)" },
                                                            neu: n.map { "Datei \($0.description)" }))
            }
        }
        return differenz
    }

    private static func felder(_ kanon: OrdnerKanon?) -> [String: OrdnerKanon] {
        guard let kanon else { return [:] }
        if case .objekt(let felder) = kanon { return felder }
        return ["Inhalt": kanon]
    }

    private static func text(_ kanon: OrdnerKanon) -> String {
        switch kanon {
        case .text(let text): text
        case .null: "–"
        default: kanon.serialisiert()
        }
    }
}
