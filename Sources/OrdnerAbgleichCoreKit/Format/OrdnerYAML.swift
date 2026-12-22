//
//  OrdnerYAML.swift
//  OrdnerAbgleichCoreKit
//
//  YAML-Hülle über Yams: lesbare Ausgabe (Literalblöcke für mehrzeilige Texte,
//  kurze Abbildungen im Flussstil, Zahlen ohne Exponent), strenges Lesen gegen ein
//  Schlüsselschema (unbekannte und doppelte Felder lehnen ab), vorläufige Kennung
//  bei fehlender `uuid`, verständliche Meldungen.
//
//  Die Ausgabe hängt nur vom Wert ab (keine Zeitstempel, feste Feldfolge, keine
//  Zeilenumbrüche nach Breite) — gleicher Bestand, gleiche Bytes.
//

import Foundation
import Yams

// MARK: - Verweis

/// Verweis auf ein anderes Objekt. Gelesen wird nur `uuid`; `titel` ist Lesehilfe für
/// Mensch und KI und zählt beim Einlesen nicht. Akzeptiert die Kurzform (nur die
/// Kennung) und die Langform `{uuid, titel}`; geschrieben wird die Langform.
public nonisolated struct OrdnerVerweis: Codable, Sendable, Hashable {
    public var uuid: UUID
    public var titel: String?

    public init(uuid: UUID, titel: String?) {
        self.uuid = uuid
        self.titel = titel
    }

    private enum CodingKeys: String, CodingKey { case uuid, titel }

    public init(from decoder: Decoder) throws {
        if let einzel = try? decoder.singleValueContainer(),
           let text = try? einzel.decode(String.self) {
            guard let uuid = UUID(uuidString: text.trimmingCharacters(in: .whitespaces)) else {
                throw DecodingError.dataCorruptedError(
                    in: einzel, debugDescription: "„\(text)“ ist keine Kennung.")
            }
            self.uuid = uuid
            self.titel = nil
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        uuid = try c.decode(UUID.self, forKey: .uuid)
        titel = try c.decodeIfPresent(String.self, forKey: .titel)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(uuid, forKey: .uuid)
        try c.encodeIfPresent(titel, forKey: .titel)
    }

    /// Schema eines Verweises für `OrdnerSchema`.
    public static let schema: OrdnerSchema = .verweis
}

// MARK: - Schema

/// Erlaubte Felder eines Dokuments. Der synthetisierte Decoder überliest unbekannte
/// Schlüssel; das Schema findet sie am Knotenbaum.
public nonisolated indirect enum OrdnerSchema: Sendable {
    /// Ein beliebiger Wert (Skalar, Liste oder Abbildung, nicht weiter geprüft).
    case wert
    /// Eine Abbildung mit genau diesen erlaubten Feldern.
    case felder([String: OrdnerSchema])
    /// Eine Liste, deren Elemente dem Schema folgen.
    case liste(OrdnerSchema)
    /// Kennung allein oder `{uuid, titel}`.
    case verweis
}

/// Grund, aus dem eine Datei abgelehnt wird — als Fehler geworfen, als Text gemeldet.
public nonisolated struct OrdnerLeseGrund: Error, Sendable, Equatable, LocalizedError {
    public var text: String
    public init(_ text: String) { self.text = text }
    public var errorDescription: String? { text }
}

// MARK: - Kodieren und Dekodieren

public nonisolated enum OrdnerYAML {

    /// Kodiert ein Dokument als UTF-8-YAML.
    /// - Parameter fluss: Schlüsselmengen, deren Abbildungen (nur mit Skalaren) im
    ///   Flussstil `{…}` erscheinen. Verweise `{uuid, titel}` und `{uuid}` immer.
    public static func kodiere<T: Encodable>(_ dokument: T, fluss: [Set<String>] = []) throws -> Data {
        let encoder = YAMLEncoder()
        encoder.options.allowUnicode = true
        encoder.options.width = -1
        let roh = try encoder.encode(dokument)
        guard let knoten = try Yams.compose(yaml: roh) else {
            return Data(roh.utf8)
        }
        let mengen = [["uuid", "titel"], ["uuid"]] + fluss
        let text = try serialisiere(gestalte(knoten, tiefe: 0, fluss: mengen))
        return Data(text.utf8)
    }

    /// Serialisiert einen Knotenbaum als lesbares UTF-8-YAML — für Apps, die ihre Dateien
    /// als Knotenbaum bauen statt über `Codable`. Gegenüber `Yams.serialize`:
    /// - Zeichen außerhalb der BMP (Emoji wie 👥) stehen als Zeichen, nicht als
    ///   `"\U0001F465"` (libyaml hält sie für nicht druckbar).
    /// - Texte (Tag `str`) im einfachen Stil, die ein YAML-1.1- oder -1.2-Leser als Zahl,
    ///   Wahrheitswert, Uhrzeit, Datum oder `null` läse (`00:00`, `yes`, `~`, `0x1f` …),
    ///   stehen in einfachen Anführungszeichen (`brauchtAnfuehrungszeichen(_:)`).
    /// Ohne Zeilenumbruch nach Breite; die Ausgabe hängt nur vom Knotenbaum ab.
    public static func serialisiere(_ knoten: Node) throws -> String {
        var ersetzt = false
        let vorbereitet = bereite(knoten, ersetzt: &ersetzt)
        let text = try Yams.serialize(node: vorbereitet, width: -1, allowUnicode: true)
        return ersetzt ? stelleZeichenHer(text) : text
    }

    /// Ob ein Text ohne Anführungszeichen von einem YAML-1.1- oder -1.2-Leser als etwas
    /// anderes als Text gelesen würde: leer, `null`/`~`, Wahrheitswerte (`yes`, `no`, `on`,
    /// `off`, `y`, `n`, `true` … in allen üblichen Schreibweisen), Zahlen (auch `1_000`,
    /// `0x1f`, `0o17`, `0b101`, `.5`, `1e3`, `.inf`, `.nan`), Sexagesimales und
    /// Uhrzeiten (`1:30`, `00:00`, `12:30:15`), Datum und Zeitpunkt, `<<` und `=`.
    public static func brauchtAnfuehrungszeichen(_ text: String) -> Bool {
        if text.isEmpty { return true }
        if mehrdeutigeWoerter.contains(text) { return true }
        // Alle übrigen Formen (Zahl, Uhrzeit, Datum, .inf, .nan) beginnen mit Ziffer,
        // Vorzeichen oder Punkt — alles andere ist ohne Regex entschieden (K12: die
        // Regex-Prüfung je Skalar kostete rund 0,5 ms und machte das Abbild 10× langsamer).
        guard let erstes = text.utf8.first, zahlAnfang.contains(erstes) else { return false }
        let r = MehrdeutigRegex.self
        if text.wholeMatch(of: r.ganzzahl) != nil { return true }
        if text.wholeMatch(of: r.sexagesimal) != nil { return true }
        if text.wholeMatch(of: r.gleitkomma) != nil, text.contains(where: \.isNumber) { return true }
        if text.wholeMatch(of: r.exponent) != nil { return true }
        if text.wholeMatch(of: r.sonderzahl) != nil { return true }
        if text.wholeMatch(of: r.datum) != nil { return true }
        return false
    }

    /// Wörter, die ein YAML-1.1- oder -1.2-Leser nicht als Text liest.
    private static let mehrdeutigeWoerter: Set<String> = [
        "~", "null", "Null", "NULL", "<<", "=",
        "y", "Y", "yes", "Yes", "YES", "n", "N", "no", "No", "NO",
        "true", "True", "TRUE", "false", "False", "FALSE", "on", "On", "ON", "off", "Off", "OFF",
    ]

    /// Erste Bytes, mit denen eine Zahl, Uhrzeit oder ein Datum beginnen kann.
    private static let zahlAnfang: Set<UInt8> = Set("+-.0123456789".utf8)

    /// Einmal übersetzte Muster für Texte, die mit Ziffer, Vorzeichen oder Punkt beginnen.
    private enum MehrdeutigRegex {
        // Ganzzahlen (dezimal, binär, oktal, hexadezimal, mit Unterstrichen).
        nonisolated(unsafe) static let ganzzahl = #/[-+]?(0b[01_]+|0o?[0-7_]+|0x[0-9a-fA-F_]+|[0-9][0-9_]*)/#
        // Sexagesimal und Uhrzeiten, auch mit Nachkommastellen.
        nonisolated(unsafe) static let sexagesimal = #/[-+]?[0-9][0-9_]*(:[0-5]?[0-9])+(\.[0-9_]*)?/#
        nonisolated(unsafe) static let gleitkomma = #/[-+]?([0-9][0-9_]*)?\.[0-9_]*([eE][-+]?[0-9]+)?/#
        nonisolated(unsafe) static let exponent = #/[-+]?[0-9][0-9_]*[eE][-+]?[0-9]+/#
        nonisolated(unsafe) static let sonderzahl = #/[-+]?\.(inf|Inf|INF)|\.(nan|NaN|NAN)/#
        // Datum und Zeitpunkt.
        nonisolated(unsafe) static let datum = #/[0-9]{4}-[0-9]{1,2}-[0-9]{1,2}(([Tt]|[ \t]+).*)?/#
    }

    // MARK: Serialisieren

    private static let platzhalterAnfang: Unicode.Scalar = "\u{E000}"
    private static let platzhalterEnde: Unicode.Scalar = "\u{E001}"

    /// Quotet mehrdeutige Texte und ersetzt Zeichen außerhalb der BMP durch Platzhalter
    /// aus dem privaten Bereich, die libyaml als druckbar ausgibt.
    private static func bereite(_ knoten: Node, ersetzt: inout Bool) -> Node {
        switch knoten {
        case .scalar(let skalar):
            var stil = skalar.style
            let istText = Resolver.default.resolveTag(of: knoten) == .str
            // libyaml quotet Texte mit Zeichen außerhalb der BMP doppelt (und escaped sie);
            // mit Platzhaltern genügt wieder der einfache Stil, sofern der Text es zulässt.
            if istText, stil == .doubleQuoted, skalar.string.unicodeScalars.contains(where: { $0.value > 0xFFFF }),
               !skalar.string.contains("\n") {
                stil = .any
            }
            if (stil == .plain || stil == .any), istText,
               !skalar.string.contains("\n"), brauchtAnfuehrungszeichen(skalar.string) {
                stil = .singleQuoted
            }
            let text = platzhalter(skalar.string, ersetzt: &ersetzt)
            return .scalar(Node.Scalar(text, skalar.tag, stil))
        case .mapping(let mapping):
            var paare: [(Node, Node)] = []
            for (k, v) in mapping { paare.append((bereite(k, ersetzt: &ersetzt), bereite(v, ersetzt: &ersetzt))) }
            return .mapping(Node.Mapping(paare, mapping.tag, mapping.style))
        case .sequence(let sequenz):
            return .sequence(Node.Sequence(sequenz.map { bereite($0, ersetzt: &ersetzt) }, sequenz.tag, sequenz.style))
        case .alias:
            return knoten
        }
    }

    private static func platzhalter(_ text: String, ersetzt: inout Bool) -> String {
        guard text.unicodeScalars.contains(where: { $0.value > 0xFFFF }),
              !text.unicodeScalars.contains(where: { $0 == platzhalterAnfang || $0 == platzhalterEnde }) else { return text }
        var ergebnis = String.UnicodeScalarView()
        for skalar in text.unicodeScalars {
            if skalar.value > 0xFFFF {
                ergebnis.append(platzhalterAnfang)
                ergebnis.append(contentsOf: String(skalar.value, radix: 16, uppercase: true).unicodeScalars)
                ergebnis.append(platzhalterEnde)
            } else {
                ergebnis.append(skalar)
            }
        }
        ersetzt = true
        return String(ergebnis)
    }

    private static func stelleZeichenHer(_ text: String) -> String {
        var ergebnis = String.UnicodeScalarView()
        var puffer: String.UnicodeScalarView?
        for skalar in text.unicodeScalars {
            if var offen = puffer {
                if skalar == platzhalterEnde {
                    if let wert = UInt32(String(offen), radix: 16), let zeichen = Unicode.Scalar(wert) {
                        ergebnis.append(zeichen)
                    } else {
                        ergebnis.append(platzhalterAnfang)
                        ergebnis.append(contentsOf: offen)
                        ergebnis.append(skalar)
                    }
                    puffer = nil
                } else {
                    offen.append(skalar)
                    puffer = offen
                }
            } else if skalar == platzhalterAnfang {
                puffer = String.UnicodeScalarView()
            } else {
                ergebnis.append(skalar)
            }
        }
        if let offen = puffer {
            ergebnis.append(platzhalterAnfang)
            ergebnis.append(contentsOf: offen)
        }
        return String(ergebnis)
    }

    /// Liest ein Dokument aus UTF-8-YAML, ohne Schemaprüfung.
    public static func dekodiere<T: Decodable>(_ typ: T.Type, aus daten: Data) throws -> T {
        guard let text = String(data: daten, encoding: .utf8) else {
            throw OrdnerLeseGrund("Die Datei ist kein UTF-8-Text.")
        }
        return try YAMLDecoder().decode(typ, from: text)
    }

    /// Dekodiert streng: unbekannte oder doppelte Felder lehnen ab. Fehlt `uuid` und
    /// ist ein Ersatz gegeben, wird er eingesetzt und `ohneKennung` gemeldet.
    /// - Throws: `OrdnerLeseGrund` mit verständlicher Meldung.
    public static func dekodiereStreng<T: Decodable>(_ typ: T.Type, aus daten: Data, schema: OrdnerSchema,
                                                    ersatz: UUID? = nil,
                                                    kennungsFeld: String = "uuid") throws -> (T, ohneKennung: Bool) {
        try dekodiereStreng(typ, knoten: try knoten(daten), schema: schema, ersatz: ersatz, kennungsFeld: kennungsFeld)
    }

    /// Wie oben, für einen schon gelesenen Knoten (z. B. ein Listeneintrag).
    public static func dekodiereStreng<T: Decodable>(_ typ: T.Type, knoten roh: Node, schema: OrdnerSchema,
                                                    ersatz: UUID? = nil,
                                                    kennungsFeld: String = "uuid") throws -> (T, ohneKennung: Bool) {
        guard case .mapping(var abbildung) = roh else {
            throw OrdnerLeseGrund("Erwartet wird eine Abbildung mit Feldern.")
        }
        let fremd = unbekannteFelder(roh, schema)
        guard fremd.isEmpty else { throw OrdnerLeseGrund(fremd.joined(separator: " ")) }
        var ohneKennung = false
        if let ersatz, abbildung[kennungsFeld] == nil {
            abbildung[kennungsFeld] = Node(ersatz.uuidString)
            ohneKennung = true
        }
        do {
            return (try YAMLDecoder().decode(typ, from: Node.mapping(abbildung)), ohneKennung)
        } catch let fehler as DecodingError {
            throw OrdnerLeseGrund(beschreibe(fehler))
        } catch {
            throw OrdnerLeseGrund("Die YAML ist nicht lesbar: \(error.localizedDescription)")
        }
    }

    /// Knotenbaum einer Datei.
    /// - Throws: `OrdnerLeseGrund` (kein UTF-8, nicht lesbar, leer).
    public static func knoten(_ daten: Data) throws -> Node {
        guard let text = String(data: daten, encoding: .utf8) else {
            throw OrdnerLeseGrund("Die Datei ist kein UTF-8-Text.")
        }
        let knoten: Node?
        do {
            knoten = try Yams.compose(yaml: text)
        } catch {
            let zeile = String(describing: error).split(separator: "\n").first.map(String.init) ?? ""
            throw OrdnerLeseGrund("Die YAML ist nicht lesbar: \(zeile)")
        }
        guard let knoten else { throw OrdnerLeseGrund("Die Datei ist leer.") }
        return knoten
    }

    /// Unbekannte und doppelte Felder, als lesbare Meldungen.
    public static func unbekannteFelder(_ knoten: Node, _ schema: OrdnerSchema) -> [String] {
        var meldungen: [String] = []
        pruefe(knoten, schema, pfad: "", meldungen: &meldungen)
        return meldungen
    }

    /// Kennung einer abgelehnten Datei, soweit lesbar — damit ein abgelehntes Objekt
    /// nicht als „außen gelöscht“ gilt.
    public static func kennungNachsicht(_ daten: Data, kennungsFeld: String = "uuid") -> UUID? {
        guard let text = String(data: daten, encoding: .utf8) else { return nil }
        if let knoten = try? Yams.compose(yaml: text), let wert = knoten[kennungsFeld]?.string,
           let uuid = UUID(uuidString: wert.trimmingCharacters(in: .whitespaces)) {
            return uuid
        }
        for zeile in text.split(separator: "\n") {
            let z = zeile.trimmingCharacters(in: .whitespaces)
            guard z.hasPrefix(kennungsFeld + ":") else { continue }
            let wert = z.dropFirst(kennungsFeld.count + 1).trimmingCharacters(in: CharacterSet(charactersIn: " '\""))
            if let uuid = UUID(uuidString: wert) { return uuid }
        }
        return nil
    }

    // MARK: Prüfen

    private static func pruefe(_ knoten: Node, _ schema: OrdnerSchema, pfad: String, meldungen: inout [String]) {
        switch schema {
        case .wert:
            return
        case .liste(let element):
            guard case .sequence(let liste) = knoten else { return }
            for (index, kind) in liste.enumerated() {
                pruefe(kind, element, pfad: "\(pfad)[\(index + 1)]", meldungen: &meldungen)
            }
        case .verweis:
            guard case .mapping = knoten else { return }
            pruefe(knoten, .felder(["uuid": .wert, "titel": .wert]), pfad: pfad, meldungen: &meldungen)
        case .felder(let felder):
            guard case .mapping(let abbildung) = knoten else { return }
            var gesehen = Set<String>()
            for (schluessel, wert) in abbildung {
                let name = schluessel.string ?? "?"
                let voll = pfad.isEmpty ? name : pfad + "." + name
                guard gesehen.insert(name).inserted else {
                    meldungen.append("Feld „\(voll)“ steht doppelt.")
                    continue
                }
                guard let unter = felder[name] else {
                    meldungen.append("Unbekanntes Feld „\(voll)“.")
                    continue
                }
                pruefe(wert, unter, pfad: voll, meldungen: &meldungen)
            }
        }
    }

    private static func feldpfad(_ pfad: [CodingKey]) -> String {
        var text = ""
        for schluessel in pfad {
            if let index = schluessel.intValue {
                text += "[\(index + 1)]"
            } else if !schluessel.stringValue.isEmpty {
                text += (text.isEmpty ? "" : ".") + schluessel.stringValue
            }
        }
        return text
    }

    private static func beschreibe(_ fehler: DecodingError) -> String {
        switch fehler {
        case .keyNotFound(let schluessel, let kontext):
            return "Pflichtfeld „\(feldpfad(kontext.codingPath + [schluessel]))“ fehlt."
        case .valueNotFound(_, let kontext):
            return "Feld „\(feldpfad(kontext.codingPath))“ hat keinen Wert."
        case .typeMismatch(_, let kontext):
            return "Feld „\(feldpfad(kontext.codingPath))“ hat einen ungültigen Wert."
        case .dataCorrupted(let kontext):
            return "Feld „\(feldpfad(kontext.codingPath))“: \(kontext.debugDescription)"
        @unknown default:
            return "Die YAML ist nicht lesbar."
        }
    }

    // MARK: Nachbearbeitung der Ausgabe

    nonisolated(unsafe) private static let exponentZahl = #/^-?\d+(\.\d+)?e[+-]\d+$/#

    private static func gestalte(_ knoten: Node, tiefe: Int, fluss: [Set<String>]) -> Node {
        switch knoten {
        case .mapping(let mapping):
            var paare: [(Node, Node)] = []
            for (k, v) in mapping {
                paare.append((k, gestalte(v, tiefe: tiefe + 1, fluss: fluss)))
            }
            var neu = Node.Mapping(paare, mapping.tag, mapping.style)
            let schluesselMenge = Set(mapping.keys.compactMap(\.string))
            if tiefe > 0, fluss.contains(schluesselMenge),
               paare.allSatisfy({ if case .scalar = $0.1 { true } else { false } }) {
                neu.style = .flow
            }
            return .mapping(neu)
        case .sequence(let sequenz):
            return .sequence(Node.Sequence(
                sequenz.map { gestalte($0, tiefe: tiefe + 1, fluss: fluss) },
                sequenz.tag, sequenz.style))
        case .scalar(let skalar):
            if skalar.style == .plain, skalar.string.contains("e"), skalar.string.wholeMatch(of: exponentZahl) != nil,
               let zahl = Double(skalar.string) {
                return .scalar(Node.Scalar(kurz(zahl), skalar.tag, .plain))
            }
            if skalar.string.contains("\n") {
                return .scalar(Node.Scalar(skalar.string, skalar.tag, .literal))
            }
            return knoten
        case .alias:
            return knoten
        }
    }

    /// Kürzeste Dezimalform: `1.5` statt `1.5e+0`, `3` statt `3.0`.
    private static func kurz(_ zahl: Double) -> String {
        if zahl.rounded() == zahl, abs(zahl) < 1e15 { return String(Int64(zahl)) }
        return zahl.description
    }
}
