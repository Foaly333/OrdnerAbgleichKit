//
//  OrdnerArt.swift
//  OrdnerAbgleichCoreKit
//
//  Art eines Objekts — ein offener, Text-gestützter Typ (E3). Die App legt ihre
//  Arten als statische Konstanten an:
//
//      extension OrdnerArt {
//          static let notiz: OrdnerArt = "notiz"
//      }
//
//  Im Stand steht die Art als Text; Bezeichnung, Symbol und Rang liefert die App
//  über `OrdnerAbgleichDomaene.darstellung(_:)`.
//

import Foundation

/// Art eines Objekts im Abgleich.
public nonisolated struct OrdnerArt: RawRepresentable, Hashable, Sendable, Codable,
    ExpressibleByStringLiteral, CustomStringConvertible {

    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        self.rawValue = value
    }

    public var description: String { rawValue }

    /// Datei ohne eigenes Objekt (z. B. ein Bild oder eine Vorlage an der Wurzel).
    public static let datei: OrdnerArt = "datei"
}

/// Wie eine Art in Vorschau und Meldungen erscheint, und wie der Abgleich sie zählt.
public nonisolated struct OrdnerArtDarstellung: Sendable, Equatable {
    /// Einzahl, z. B. „Notiz“.
    public var bezeichnung: String
    /// Mehrzahl, z. B. „Notizen“.
    public var mehrzahl: String
    /// Mehrzahl im Dativ für „in 3 …“, z. B. „Tagen“, „Einträgen“ (K12). Ohne Angabe
    /// abgeleitet: Mehrzahl auf -n oder -s bleibt, sonst wird -n angehängt.
    public var mehrzahlDativ: String
    /// Name eines SF Symbols, z. B. `note.text`.
    public var symbol: String
    /// Reihenfolge in Plan und Vorschau (kleiner zuerst).
    public var rang: Int
    /// Zählt als Objekt des Bestands: für „leerer Ordner = Neubeginn“, die
    /// Massenlösch-Warnung und das Angebot „In der App löschen“. Dateien ohne Objekt
    /// und reine Einstellungen zählen nicht.
    public var istBestandsobjekt: Bool

    public init(bezeichnung: String, mehrzahl: String, symbol: String, rang: Int, istBestandsobjekt: Bool = true,
                mehrzahlDativ: String? = nil) {
        self.bezeichnung = bezeichnung
        self.mehrzahl = mehrzahl
        self.mehrzahlDativ = mehrzahlDativ ?? Self.dativ(mehrzahl)
        self.symbol = symbol
        self.rang = rang
        self.istBestandsobjekt = istBestandsobjekt
    }

    /// Dativ Plural nach der Regel des Deutschen: Endet die Mehrzahl auf -n oder -s,
    /// bleibt sie („Kategorien“, „Labels“), sonst kommt -n dazu („Tage“ → „Tagen“).
    public static func dativ(_ mehrzahl: String) -> String {
        guard let letztes = mehrzahl.last, letztes != "n", letztes != "s", letztes.isLetter else { return mehrzahl }
        return mehrzahl + "n"
    }

    /// Darstellung von `OrdnerArt.datei`.
    public static let datei = OrdnerArtDarstellung(bezeichnung: "Datei", mehrzahl: "Dateien", symbol: "doc",
                                                   rang: 1_000_000, istBestandsobjekt: false)

    /// Rückfall für eine Art, die die App nicht kennt (etwa aus einem alten Stand).
    public static func unbekannt(_ art: OrdnerArt) -> OrdnerArtDarstellung {
        OrdnerArtDarstellung(bezeichnung: art.rawValue, mehrzahl: art.rawValue, symbol: "questionmark.square",
                             rang: 999_999, istBestandsobjekt: true)
    }
}
