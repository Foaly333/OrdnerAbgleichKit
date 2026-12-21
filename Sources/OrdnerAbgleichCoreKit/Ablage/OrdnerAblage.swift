//
//  OrdnerAblage.swift
//  OrdnerAbgleichCoreKit
//
//  Der „Ordner“ des Abgleichs hinter einem Protokoll: ein echter Ordner im
//  Dateisystem (`OrdnerDateisystemAblage`, koordiniert über `NSFileCoordinator`)
//  oder ein Dateibestand im Speicher (`OrdnerSpeicherAblage`, für Tests). Die
//  Engine liest und schreibt ausschließlich hierüber, immer abseits des MainActors.
//

import Foundation

/// Was beim Lesen und Schreiben übergangen wird.
public nonisolated struct OrdnerLeseRegeln: Sendable, Equatable {
    /// Ordner an der Wurzel, die weder gelesen noch angefasst werden (`.git`, Papierkorb).
    public var uebergangeneWurzelOrdner: Set<String>
    /// Ordner an der Wurzel, die überhaupt betreten werden; `nil`: alle.
    public var wurzelOrdner: Set<String>?
    /// Dateinamen, die überall übergangen werden (z. B. `.DS_Store`).
    public var ignorierteDateinamen: Set<String>
    /// Ab dieser Größe in Bytes bleibt ein Inhalt träge.
    public var grosseDateiAb: Int

    public init(uebergangeneWurzelOrdner: Set<String> = [], wurzelOrdner: Set<String>? = nil,
                ignorierteDateinamen: Set<String> = [".DS_Store"], grosseDateiAb: Int = 1 << 20) {
        self.uebergangeneWurzelOrdner = uebergangeneWurzelOrdner
        self.wurzelOrdner = wurzelOrdner
        self.ignorierteDateinamen = ignorierteDateinamen
        self.grosseDateiAb = grosseDateiAb
    }

    /// Ein Ordner (relativer Pfad) wird nicht betreten.
    public func uebergehtOrdner(_ pfad: String) -> Bool {
        let erster = pfad.split(separator: "/").first.map(String.init) ?? pfad
        if uebergangeneWurzelOrdner.contains(erster) { return true }
        if let wurzelOrdner, !wurzelOrdner.contains(erster) { return true }
        return false
    }

    /// Eine Datei (relativer Pfad) wird übergangen.
    public func uebergehtDatei(_ pfad: String) -> Bool {
        let teile = pfad.split(separator: "/")
        guard let name = teile.last else { return true }
        if ignorierteDateinamen.contains(String(name)) { return true }
        guard teile.count > 1 else { return false }
        return uebergehtOrdner(String(teile[0]))
    }
}

/// Synchrone Grundoperationen auf einer Ablage, innerhalb einer Koordination.
/// Alle Pfade sind relativ zur Wurzel, mit `/` getrennt.
public nonisolated protocol OrdnerAblageZugriff {
    /// Alle Dateien (ohne Übergangenes), Pfade in NFC.
    func vorhandeneDateien() throws -> [String]
    /// SHA-256 des jetzigen Inhalts.
    func hash(_ pfad: String) throws -> String
    /// Schreibt einen Inhalt (legt fehlende Ordner an, ersetzt eine vorhandene Datei).
    func schreibe(_ inhalt: OrdnerDateiInhalt, nach pfad: String) throws
    /// Verschiebt eine Datei (legt fehlende Ordner an).
    func verschiebe(von: String, nach: String) throws
    /// Kopiert eine Datei (legt fehlende Ordner an).
    func kopiere(von: String, nach: String) throws
    /// Entfernt eine Datei endgültig. Der Abgleich ruft das nur für Ordner, die
    /// ausdrücklich der App gehören (`OrdnerAbgleichKonfiguration.appVerwalteteOrdner`).
    func entferne(_ pfad: String) throws
    func existiert(_ pfad: String) -> Bool
    /// Entfernt Ordner, die leer sind (ignorierte Dateinamen zählen nicht), tiefste
    /// zuerst — nie die Wurzel und nie einen Ordner direkt darunter.
    func raeumeLeereOrdnerAuf(_ ordner: Set<String>)
}

/// Ein „Ordner“ für den Abgleich.
public nonisolated protocol OrdnerAblage: Sendable {
    /// Schlüssel, unter dem der Stand dieser Ablage liegt (beim Dateisystem: der Pfad).
    var standSchluessel: String { get }
    /// Name für Meldungen.
    var anzeigeName: String { get }
    /// Liest alle Dateien (ohne Übergangenes). Große Inhalte bleiben träge.
    func liesBestand(_ regeln: OrdnerLeseRegeln) throws -> [String: OrdnerDateiInhalt]
    /// Führt `arbeit` koordiniert aus (beim Dateisystem: `NSFileCoordinator`, schreibend).
    func koordiniert<T>(_ regeln: OrdnerLeseRegeln, _ arbeit: (any OrdnerAblageZugriff) throws -> T) throws -> T
}
