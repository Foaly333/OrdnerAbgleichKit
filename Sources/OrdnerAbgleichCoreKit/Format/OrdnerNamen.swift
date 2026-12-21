//
//  OrdnerNamen.swift
//  OrdnerAbgleichCoreKit
//
//  Namensbildung für Datei- und Ordnernamen und relative Pfade.
//

import Foundation

/// Namensregeln: aus einem Titel wird ein Datei- oder Ordnername.
public nonisolated enum OrdnerNamen {

    /// Höchstlänge des Titelteils eines Namens in Zeichen.
    public static let hoechstlaenge = 80

    /// Ersatz für einen Titel, der nach dem Bereinigen leer ist.
    public static let leererName = "unbenannt"

    /// Ordner- bzw. Dateiname aus einem Titel: `/`, `:` und Steuerzeichen werden zu
    /// `-`, Leerraum an den Rändern entfällt, führende Punkte werden zu `-` (sonst
    /// entstünde eine versteckte Datei), höchstens 80 Zeichen, Unicode in NFC.
    public static func bereinigt(_ titel: String) -> String {
        var skalare = String.UnicodeScalarView()
        for skalar in titel.unicodeScalars {
            if skalar == "/" || skalar == ":" || CharacterSet.controlCharacters.contains(skalar) {
                skalare.append("-")
            } else {
                skalare.append(skalar)
            }
        }
        var name = String(skalare)
            .precomposedStringWithCanonicalMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if name.hasPrefix(".") {
            let punkte = name.prefix { $0 == "." }.count
            name = String(repeating: "-", count: punkte) + name.dropFirst(punkte)
        }
        if name.count > hoechstlaenge {
            name = String(name.prefix(hoechstlaenge)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return name.isEmpty ? leererName : name
    }

    /// Vergleichsschlüssel: Die Dateisysteme von Mac und iPhone (APFS) unterscheiden
    /// weder Groß-/Kleinschreibung noch Unicode-Normalform. Zwei Namen mit gleichem
    /// Schlüssel landen in derselben Datei.
    public static func vergleichsschluessel(_ name: String) -> String {
        name.precomposedStringWithCanonicalMapping.lowercased()
    }

    /// Kollisionskürzel ` ~<die ersten n Zeichen der Kennung>`.
    public static func kuerzel(_ kennung: String, laenge: Int = 4) -> String {
        " ~" + String(kennung.prefix(laenge))
    }
}

/// Vergibt Namen innerhalb **eines** Ordners. Der erste Träger eines Namens behält
/// ihn, jeder weitere bekommt das Kürzel seiner Kennung. Aufrufer rufen in fester
/// Reihenfolge auf (z. B. nach Titel, dann Kennung), damit derselbe Bestand dieselben
/// Namen ergibt.
public nonisolated struct OrdnerNamenVergabe: Sendable {
    private var belegt: Set<String>

    /// - Parameter reserviert: Namen, die im Ordner schon feststehen (z. B. `mappe.yaml`).
    public init(reserviert: [String] = []) {
        belegt = Set(reserviert.map(OrdnerNamen.vergleichsschluessel))
    }

    /// Liefert den Namen für ein Objekt und merkt ihn sich.
    /// - Parameter endung: Anhang hinter dem Titel, z. B. `.notiz` oder `.yaml`.
    public mutating func vergib(titel: String, uuid: UUID, endung: String = "") -> String {
        vergib(titel: titel, kennung: uuid.uuidString, endung: endung)
    }

    /// Wie oben, mit einer Kennung als Text (die ersten Zeichen bilden das Kürzel).
    public mutating func vergib(titel: String, kennung: String, endung: String = "") -> String {
        let basis = OrdnerNamen.bereinigt(titel)
        var kandidat = basis + endung
        if belegt.contains(OrdnerNamen.vergleichsschluessel(kandidat)) {
            // Vier Zeichen genügen fast immer; teilen sich zwei Kennungen den Anfang,
            // wird das Kürzel länger, bis zur ganzen Kennung.
            for laenge in [4, 8, kennung.count] {
                kandidat = basis + OrdnerNamen.kuerzel(kennung, laenge: laenge) + endung
                if !belegt.contains(OrdnerNamen.vergleichsschluessel(kandidat)) { break }
            }
        }
        belegt.insert(OrdnerNamen.vergleichsschluessel(kandidat))
        return kandidat
    }
}

/// Relative Pfade, mit `/` getrennt.
public nonisolated enum OrdnerPfad {
    /// Ordner eines Pfads (`a/b/c.yaml` → `a/b`; an der Wurzel leer).
    public static func ordner(von pfad: String) -> String {
        guard let ende = pfad.lastIndex(of: "/") else { return "" }
        return String(pfad[..<ende])
    }

    /// Letzte Komponente eines Pfads.
    public static func name(von pfad: String) -> String {
        guard let ende = pfad.lastIndex(of: "/") else { return pfad }
        return String(pfad[pfad.index(after: ende)...])
    }

    /// `basis/name`; ohne Basis nur `name`.
    public static func verbinde(_ basis: String, _ name: String) -> String {
        basis.isEmpty ? name : basis + "/" + name
    }

    /// Anzahl der Komponenten.
    public static func tiefe(_ pfad: String) -> Int {
        pfad.split(separator: "/").count
    }

    /// Relativer Pfad ohne `..`, ohne führenden `/`, ohne leere Teile — ein in einer
    /// Datei genannter Pfad darf nicht aus dem Ordner hinausführen.
    public static func istSicher(_ relativ: String) -> Bool {
        guard !relativ.isEmpty, !relativ.hasPrefix("/") else { return false }
        return !relativ.split(separator: "/", omittingEmptySubsequences: false)
            .contains { $0 == ".." || $0.isEmpty }
    }
}
