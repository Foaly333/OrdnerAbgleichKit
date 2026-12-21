//
//  OrdnerKennung.swift
//  OrdnerAbgleichCoreKit
//
//  Identität eines Objekts im Abgleich: in der Regel die `uuid` aus der Datei, bei
//  Dateien ohne eigenes Objekt der Pfad, bei Objekten mit natürlicher Identität
//  (z. B. ein Datum) ein beliebiger Text der App. Pfad und Dateiname sind nie die
//  Identität eines Objekts mit Kennung: Umbenennen und Verschieben brechen nichts.
//

import CryptoKit
import Foundation

/// Kennung eines Objekts im Abgleich. Im Stand steht sie als Text (`text`).
public nonisolated struct OrdnerKennung: Hashable, Sendable, Comparable, Codable, CustomStringConvertible {

    /// Textform, unter der die Kennung im Stand steht.
    public let text: String

    /// Kennung aus einem freien Text der App (z. B. `tag:2026-12-21`).
    public init(_ text: String) {
        self.text = text
    }

    /// Kennung aus einer UUID (Textform: `uuidString`, Großbuchstaben).
    public init(_ uuid: UUID) {
        self.text = uuid.uuidString
    }

    /// Kennung aus einer UUID.
    public static func uuid(_ uuid: UUID) -> OrdnerKennung { OrdnerKennung(uuid) }

    static let dateiPraefix = "datei:"

    /// Kennung einer Datei ohne eigenes Objekt (`datei:<pfad>`).
    public static func datei(_ pfad: String) -> OrdnerKennung {
        OrdnerKennung(dateiPraefix + pfad.precomposedStringWithCanonicalMapping)
    }

    /// Die UUID, falls die Kennung eine ist.
    public var uuid: UUID? { UUID(uuidString: text) }

    /// Der Pfad, falls die Kennung für eine Datei ohne Objekt steht.
    public var dateiPfad: String? {
        text.hasPrefix(Self.dateiPraefix) ? String(text.dropFirst(Self.dateiPraefix.count)) : nil
    }

    /// Vorläufige Kennung eines Objekts, dessen Datei keine `uuid` trägt — stabil aus
    /// dem Pfad abgeleitet (eine UUID der Version 5). Der Leser einer App setzt sie und
    /// `OrdnerObjekt.ohneKennung`; beim Einlesen vergibt die App die echte Kennung und
    /// meldet sie in `OrdnerEinleseBericht.vergebeneKennungen`. Das Hinausschreiben
    /// danach trägt sie in die Datei ein.
    public static func vorlaeufig(fuer pfad: String) -> OrdnerKennung {
        OrdnerKennung(vorlaeufigeUUID(fuer: pfad))
    }

    /// Wie `vorlaeufig(fuer:)`, als UUID — für Leser, die eine UUID ins Dokument setzen.
    public static func vorlaeufigeUUID(fuer pfad: String) -> UUID {
        let digest = SHA256.hash(data: Data(("ohne-kennung:" + pfad.precomposedStringWithCanonicalMapping).utf8))
        var b = Array(digest.prefix(16))
        b[6] = (b[6] & 0x0F) | 0x50
        b[8] = (b[8] & 0x3F) | 0x80
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
                           b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.text < rhs.text }
    public var description: String { text }

    public init(from decoder: Decoder) throws {
        text = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(text)
    }
}
