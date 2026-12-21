//
//  OrdnerKanon.swift
//  OrdnerAbgleichCoreKit
//
//  Kanonische Form eines Objekts und die beiden Signaturen (E20 der Vorlage).
//
//  Je Objekt zwei Signaturen, beide SHA-256 über eine kanonische Form (JSON mit
//  sortierten Schlüsseln, ohne Leerraum; Dateiinhalte als ihr Hash) — stabil über
//  Läufe und Prozesse:
//  - `alles`: alles, was die App hinausschreibt (auch Lesehilfen wie Titel in
//    Verweisen und Dateinamen),
//  - `lesbar`: nur, was die App zurückliest.
//  Die App liefert den Kanon ihres Dokuments je Umfang; das Kit setzt Art und Eltern
//  hinzu. Der Pfad gehört zu keiner Signatur: Er ist Darstellung.
//

import Foundation

/// Wert der kanonischen Form. Zahlen stehen als Text, damit die Form nicht von der
/// Gleitkommadarstellung eines Encoders abhängt.
public nonisolated indirect enum OrdnerKanon: Sendable, Equatable {
    case null
    case text(String)
    case liste([OrdnerKanon])
    case objekt([String: OrdnerKanon])

    /// Optionaler Text; `nil` wird `.null`.
    public static func optional(_ wert: String?) -> OrdnerKanon {
        wert.map { OrdnerKanon.text($0) } ?? .null
    }

    /// Zahl oder anderer Wert über seine Beschreibung; `nil` wird `.null`.
    public static func wert<T: CustomStringConvertible>(_ wert: T?) -> OrdnerKanon {
        wert.map { OrdnerKanon.text($0.description) } ?? .null
    }

    /// Inhalt einer Datei als Hash; `nil` wird `.null`.
    public static func inhalt(_ inhalt: OrdnerDateiInhalt?) -> OrdnerKanon {
        inhalt.map { OrdnerKanon.text($0.hash) } ?? .null
    }

    /// Liste ohne Bedeutung der Reihenfolge: nach serialisierter Form sortiert.
    public static func menge(_ werte: [OrdnerKanon]) -> OrdnerKanon {
        .liste(werte.sorted { $0.serialisiert() < $1.serialisiert() })
    }

    /// JSON mit sortierten Schlüsseln, ohne Leerraum.
    public func serialisiert() -> String {
        var ausgabe = ""
        schreibe(in: &ausgabe)
        return ausgabe
    }

    private func schreibe(in ausgabe: inout String) {
        switch self {
        case .null:
            ausgabe += "null"
        case .text(let text):
            Self.schreibeText(text, in: &ausgabe)
        case .liste(let liste):
            ausgabe += "["
            for (index, wert) in liste.enumerated() {
                if index > 0 { ausgabe += "," }
                wert.schreibe(in: &ausgabe)
            }
            ausgabe += "]"
        case .objekt(let felder):
            ausgabe += "{"
            for (index, schluessel) in felder.keys.sorted().enumerated() {
                if index > 0 { ausgabe += "," }
                Self.schreibeText(schluessel, in: &ausgabe)
                ausgabe += ":"
                felder[schluessel]?.schreibe(in: &ausgabe)
            }
            ausgabe += "}"
        }
    }

    private static func schreibeText(_ text: String, in ausgabe: inout String) {
        ausgabe += "\""
        for skalar in text.unicodeScalars {
            switch skalar {
            case "\"": ausgabe += "\\\""
            case "\\": ausgabe += "\\\\"
            case _ where skalar.value < 0x20:
                ausgabe += "\\u" + String(format: "%04x", skalar.value)
            default:
                ausgabe.unicodeScalars.append(skalar)
            }
        }
        ausgabe += "\""
    }
}

/// Umfang des Kanons, den die App liefert.
public nonisolated enum OrdnerKanonUmfang: Sendable, Equatable {
    /// Alles, was die App hinausschreibt — auch Lesehilfen.
    case alles
    /// Nur, was die App zurückliest.
    case lesbar
}

/// Das Signaturpaar eines Objekts auf einer Seite.
public nonisolated struct OrdnerSignaturPaar: Sendable, Equatable {
    public var alles: String
    public var lesbar: String

    public init(alles: String, lesbar: String) {
        self.alles = alles
        self.lesbar = lesbar
    }

    public init<D>(_ objekt: OrdnerObjekt<D>) {
        self.init(alles: objekt.signaturAlles, lesbar: objekt.signaturLesbar)
    }

    public init(_ eintrag: OrdnerStandEintrag) {
        self.init(alles: eintrag.signaturAlles, lesbar: eintrag.signaturLesbar)
    }
}

nonisolated enum OrdnerSignatur {

    /// Kanon samt Art und (wenn `mitLage`) Eltern.
    static func huelle(art: OrdnerArt, eltern: OrdnerKennung?, mitLage: Bool, inhalt: OrdnerKanon) -> OrdnerKanon {
        var felder: [String: OrdnerKanon] = ["art": .text(art.rawValue), "inhalt": inhalt]
        if mitLage { felder["eltern"] = .optional(eltern?.text) }
        return .objekt(felder)
    }

    /// Setzt alle Signaturen eines Objekts über den Kanon der App.
    static func versehe<D: OrdnerAbgleichDomaene>(_ objekt: inout OrdnerObjekt<D.Dokument>, domaene: D) {
        let alles = domaene.kanon(objekt, umfang: .alles)
        let lesbar = domaene.kanon(objekt, umfang: .lesbar)
        objekt.signaturAlles = OrdnerHash.hex(huelle(art: objekt.art, eltern: objekt.eltern, mitLage: true, inhalt: alles).serialisiert())
        objekt.signaturLesbar = OrdnerHash.hex(huelle(art: objekt.art, eltern: objekt.eltern, mitLage: true, inhalt: lesbar).serialisiert())
        objekt.signaturInhalt = OrdnerHash.hex(huelle(art: objekt.art, eltern: nil, mitLage: false, inhalt: lesbar).serialisiert())
    }
}
