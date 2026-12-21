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
        let text = try Yams.serialize(
            node: gestalte(knoten, tiefe: 0, fluss: mengen),
            width: -1,
            allowUnicode: true
        )
        return Data(text.utf8)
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

    private static var exponentZahl: Regex<(Substring, Substring?)> { #/^-?\d+(\.\d+)?e[+-]\d+$/# }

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
            if skalar.style == .plain, skalar.string.wholeMatch(of: exponentZahl) != nil,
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
