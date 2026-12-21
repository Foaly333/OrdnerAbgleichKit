//
//  OrdnerObjekt.swift
//  OrdnerAbgleichCoreKit
//
//  Ein Objekt, wie der Leser der App es aus einem Dateibestand liest — aus dem
//  Abbild der App ebenso wie aus dem Ordner. So sind beide Seiten je Kennung
//  vergleichbar, und Umbenennen oder Verschieben erscheint als Änderung des Objekts
//  statt als Löschen und Neuanlage.
//

import Foundation

/// Ein Objekt des Ordners bzw. des Abbilds.
public nonisolated struct OrdnerObjekt<Dokument: Sendable>: Sendable {
    public var kennung: OrdnerKennung
    public var art: OrdnerArt
    /// Titel für Plan und Vorschau.
    public var titel: String
    /// Hauptdatei relativ zur Wurzel. Teilen sich mehrere Objekte eine Datei (E6), ist
    /// es diese Datei; der Leser kann eine Stelle anhängen, die nur der Anzeige dient.
    public var pfad: String
    /// Elternobjekt aus der Lage im Ordner (oder aus dem Dokument). Weicht es zwischen
    /// App und Ordner ab, ist das Objekt „verschoben“.
    public var eltern: OrdnerKennung?
    /// Das dekodierte Dokument der App.
    public var dokument: Dokument
    /// Alle Dateien des Objekts (E6: auch mehrere; eine Datei auch bei mehreren
    /// Objekten). Pfad relativ zur Wurzel → Inhalt. Sie werden geschrieben, geschützt,
    /// verschoben und im Stand mit ihrem Hash festgehalten.
    public var dateien: [String: OrdnerDateiInhalt]
    /// Die Datei trägt keine Kennung; `kennung` ist vorläufig
    /// (`OrdnerKennung.vorlaeufig(fuer:)`). Die App vergibt die echte beim Einlesen.
    public var ohneKennung: Bool

    /// Signatur über alles, was die App hinausschreibt (vom Kit gesetzt).
    public internal(set) var signaturAlles = ""
    /// Signatur über das, was die App zurückliest (vom Kit gesetzt).
    public internal(set) var signaturLesbar = ""
    /// Wie `signaturLesbar`, aber ohne Eltern — unterscheidet „verschoben“ von „geändert“.
    var signaturInhalt = ""

    public init(kennung: OrdnerKennung, art: OrdnerArt, titel: String, pfad: String, eltern: OrdnerKennung? = nil,
                dokument: Dokument, dateien: [String: OrdnerDateiInhalt], ohneKennung: Bool = false) {
        self.kennung = kennung
        self.art = art
        self.titel = titel
        self.pfad = pfad.precomposedStringWithCanonicalMapping
        self.eltern = eltern
        self.dokument = dokument
        var normiert: [String: OrdnerDateiInhalt] = [:]
        for (p, inhalt) in dateien { normiert[p.precomposedStringWithCanonicalMapping] = inhalt }
        self.dateien = normiert
        self.ohneKennung = ohneKennung
    }

    /// Ordner, gegen den in der Datei genannte Namen aufgelöst werden.
    public var basis: String { OrdnerPfad.ordner(von: pfad) }

    /// Inhalt einer im Dokument genannten Datei (relativ zu `basis`). Die Dateisysteme
    /// unterscheiden Groß-/Kleinschreibung nicht, deshalb zur Not über den
    /// Vergleichsschlüssel.
    public func datei(_ verweis: String) -> OrdnerDateiInhalt? {
        let voll = OrdnerPfad.verbinde(basis, verweis.precomposedStringWithCanonicalMapping)
        if let inhalt = dateien[voll] { return inhalt }
        let schluessel = OrdnerNamen.vergleichsschluessel(voll)
        return dateien.first { OrdnerNamen.vergleichsschluessel($0.key) == schluessel }?.value
    }
}

extension OrdnerObjekt: Equatable where Dokument: Equatable {}

/// Eine abgelehnte Datei bzw. ein abgelehntes Objekt.
public nonisolated struct OrdnerAbgelehnt: Sendable, Equatable {
    /// Pfad für die Anzeige; bei einem Eintrag einer gemeinsamen Datei z. B. `datei.yaml[3]`.
    public var pfad: String
    public var grund: String
    /// Kennung, soweit sie sich trotz des Fehlers ermitteln ließ — damit ein
    /// abgelehntes Objekt nicht als „außen gelöscht“ gilt.
    public var kennung: OrdnerKennung?
    public var art: OrdnerArt?
    /// Dateien, die das Abgelehnte belegt: Sie werden weder überschrieben noch entfernt.
    public var bereich: OrdnerDateibereich

    /// - Parameter bereich: ohne Angabe genau `pfad`.
    public init(pfad: String, grund: String, kennung: OrdnerKennung? = nil, art: OrdnerArt? = nil,
                bereich: OrdnerDateibereich? = nil) {
        self.pfad = pfad
        self.grund = grund
        self.kennung = kennung
        self.art = art
        self.bereich = bereich ?? OrdnerDateibereich(pfade: [pfad])
    }
}

/// Dateien, die zusammengehören: genaue Pfade und ganze Ordner.
public nonisolated struct OrdnerDateibereich: Sendable, Equatable {
    public var pfade: Set<String>
    /// Ordner (relativ, ohne `/` am Ende), deren gesamter Inhalt dazugehört.
    public var ordner: Set<String>

    public init(pfade: Set<String> = [], ordner: Set<String> = []) {
        self.pfade = Set(pfade.map(\.precomposedStringWithCanonicalMapping))
        self.ordner = Set(ordner.map(\.precomposedStringWithCanonicalMapping))
    }

    /// Gehört `pfad` dazu? (Vergleich ohne Groß-/Kleinschreibung.)
    public func enthaelt(_ pfad: String) -> Bool {
        let s = OrdnerNamen.vergleichsschluessel(pfad)
        if pfade.contains(where: { OrdnerNamen.vergleichsschluessel($0) == s }) { return true }
        return ordner.contains { s.hasPrefix(OrdnerNamen.vergleichsschluessel($0) + "/") }
    }
}

/// Was der Leser einer App aus einem Dateibestand liest.
public nonisolated struct OrdnerLesung<Dokument: Sendable>: Sendable {
    public var objekte: [OrdnerObjekt<Dokument>]
    public var abgelehnt: [OrdnerAbgelehnt]
    /// Dateien, die zu keinem Objekt gehören und nicht abgelehnt sind (z. B. eine nicht
    /// genannte Datei in einem Objektordner). Sie verhindern „leerer Ordner“.
    public var nichtZugeordnet: [String]

    public init(objekte: [OrdnerObjekt<Dokument>] = [], abgelehnt: [OrdnerAbgelehnt] = [], nichtZugeordnet: [String] = []) {
        self.objekte = objekte
        self.abgelehnt = abgelehnt
        self.nichtZugeordnet = nichtZugeordnet
    }
}

/// Ergebnis eines Lesevorgangs nach den Prüfungen des Kits.
public nonisolated struct OrdnerLeseErgebnis<Dokument: Sendable>: Sendable {
    public var objekte: [OrdnerKennung: OrdnerObjekt<Dokument>] = [:]
    /// Nach Pfad sortiert.
    public var abgelehnt: [OrdnerAbgelehnt] = []
    /// Sortiert.
    public var nichtZugeordnet: [String] = []

    public init(objekte: [OrdnerKennung: OrdnerObjekt<Dokument>] = [:], abgelehnt: [OrdnerAbgelehnt] = [],
                nichtZugeordnet: [String] = []) {
        self.objekte = objekte
        self.abgelehnt = abgelehnt
        self.nichtZugeordnet = nichtZugeordnet
    }
}

/// Welche Seite der Leser gerade liest — für Prüfungen, die nur für den Ordner gelten.
public nonisolated enum OrdnerSeite: Sendable, Equatable {
    /// Das Abbild der App.
    case app
    /// Der Ordner.
    case ordner
}

/// Ein Verweis eines Objekts auf ein anderes, für die Verweisprüfung des Kits.
public nonisolated struct OrdnerVerweisAngabe: Sendable, Equatable {
    /// Ziel des Verweises.
    public var ziel: OrdnerKennung
    /// Erlaubte Arten des Ziels; leer: jede.
    public var arten: Set<OrdnerArt>
    /// Stelle im Dokument für die Meldung, z. B. `schlagworte[2]`.
    public var stelle: String
    /// Das Objekt enthält das Ziel (für die Ringprüfung: ein Objekt darf sich nicht
    /// selbst enthalten, auch nicht über andere).
    public var enthaelt: Bool

    public init(ziel: OrdnerKennung, arten: Set<OrdnerArt> = [], stelle: String, enthaelt: Bool = false) {
        self.ziel = ziel
        self.arten = arten
        self.stelle = stelle
        self.enthaelt = enthaelt
    }
}
