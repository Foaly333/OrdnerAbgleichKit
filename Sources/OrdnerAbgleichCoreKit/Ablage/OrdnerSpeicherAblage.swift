//
//  OrdnerSpeicherAblage.swift
//  OrdnerAbgleichCoreKit
//
//  Ein Dateibestand `[Pfad: Data]` im Speicher als „Ordner“ — für Tests der App
//  und des Pakets: derselbe Abgleich, ohne Dateisystem.
//

import Foundation
import Synchronization

/// Ein „Ordner“ im Speicher. Threadsicher; alle Pfade relativ, in NFC.
public nonisolated final class OrdnerSpeicherAblage: OrdnerAblage {

    private let inhalt: Mutex<[String: Data]>
    public let standSchluessel: String
    public let anzeigeName: String

    /// - Parameters:
    ///   - dateien: Anfangsbestand.
    ///   - name: Name für Meldungen und Schlüssel des Stands.
    public init(dateien: [String: Data] = [:], name: String = "Speicher-\(UUID().uuidString)") {
        var normiert: [String: Data] = [:]
        for (pfad, daten) in dateien { normiert[pfad.precomposedStringWithCanonicalMapping] = daten }
        self.inhalt = Mutex(normiert)
        self.standSchluessel = "speicher:" + name
        self.anzeigeName = name
    }

    /// Der ganze Bestand (auch Übergangenes wie der Papierkorb).
    public var dateien: [String: Data] {
        get { inhalt.withLock { $0 } }
        set { inhalt.withLock { $0 = newValue } }
    }

    /// Inhalt einer Datei.
    public subscript(pfad: String) -> Data? {
        get { inhalt.withLock { $0[pfad.precomposedStringWithCanonicalMapping] } }
        set { inhalt.withLock { $0[pfad.precomposedStringWithCanonicalMapping] = newValue } }
    }

    /// Text einer Datei (UTF-8).
    public func text(_ pfad: String) -> String? {
        self[pfad].flatMap { String(data: $0, encoding: .utf8) }
    }

    public func liesBestand(_ regeln: OrdnerLeseRegeln) throws -> [String: OrdnerDateiInhalt] {
        let alle = dateien
        var ergebnis: [String: OrdnerDateiInhalt] = [:]
        for (pfad, daten) in alle where !regeln.uebergehtDatei(pfad) {
            ergebnis[pfad] = OrdnerDateiInhalt(daten)
        }
        return ergebnis
    }

    public func koordiniert<T>(_ regeln: OrdnerLeseRegeln, _ arbeit: (any OrdnerAblageZugriff) throws -> T) throws -> T {
        try arbeit(Zugriff(ablage: self, regeln: regeln))
    }

    private struct Zugriff: OrdnerAblageZugriff {
        let ablage: OrdnerSpeicherAblage
        let regeln: OrdnerLeseRegeln

        private func lies(_ pfad: String) throws -> Data {
            guard let daten = ablage[pfad] else {
                throw OrdnerAbgleichFehler.lesenFehlgeschlagen(pfad: pfad, detail: "Die Datei gibt es nicht.")
            }
            return daten
        }

        func vorhandeneDateien() throws -> [String] {
            ablage.dateien.keys.filter { !regeln.uebergehtDatei($0) }.sorted()
        }

        func hash(_ pfad: String) throws -> String { OrdnerHash.hex(try lies(pfad)) }

        func schreibe(_ inhalt: OrdnerDateiInhalt, nach pfad: String) throws {
            do {
                ablage[pfad] = try inhalt.daten()
            } catch {
                throw OrdnerAbgleichFehler.schreibenFehlgeschlagen(pfad: pfad, detail: error.localizedDescription)
            }
        }

        func verschiebe(von: String, nach: String) throws {
            let daten = try lies(von)
            ablage[von] = nil
            ablage[nach] = daten
        }

        func kopiere(von: String, nach: String) throws {
            ablage[nach] = try lies(von)
        }

        func entferne(_ pfad: String) throws {
            _ = try lies(pfad)
            ablage[pfad] = nil
        }

        func existiert(_ pfad: String) -> Bool { ablage[pfad] != nil }

        /// Im Speicher gibt es keine leeren Ordner.
        func raeumeLeereOrdnerAuf(_ ordner: Set<String>) {}
    }
}
