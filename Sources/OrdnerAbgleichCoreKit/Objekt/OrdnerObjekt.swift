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
    /// Folge-Ablehnung: Das Objekt ist für sich lesbar, hängt aber an diesen abgelehnten
    /// Objekten (z. B. ein Verweis auf ein Objekt, dessen Datei abgelehnt ist). Leer: Die
    /// Ablehnung hat einen eigenen Grund. Die Vorschau zeigt Folge-Ablehnungen getrennt
    /// von den ursächlichen (Referenz R14).
    public var folgeVon: [OrdnerKennung]

    /// - Parameters:
    ///   - bereich: ohne Angabe genau `pfad`.
    ///   - folgeVon: abgelehnte Objekte, an denen diese Ablehnung hängt; leer, wenn sie einen
    ///     eigenen Grund hat.
    public init(pfad: String, grund: String, kennung: OrdnerKennung? = nil, art: OrdnerArt? = nil,
                bereich: OrdnerDateibereich? = nil, folgeVon: [OrdnerKennung] = []) {
        self.pfad = pfad
        self.grund = grund
        self.kennung = kennung
        self.art = art
        self.bereich = bereich ?? OrdnerDateibereich(pfade: [pfad])
        self.folgeVon = folgeVon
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
    /// Vom Kit abgelehnte Objekte (Verweise, Art, Ring, Vorprüfung) in ihrer gelesenen Form —
    /// für die Vorprüfung der App, damit alle Gründe auf einmal sichtbar werden.
    var abgelehnteObjekte: [OrdnerKennung: OrdnerObjekt<Dokument>] = [:]
    /// Abgelehnte Fassungen, die gegenüber dem Stand **unverändert** sind (Referenz R14):
    /// Kennung → Dateien im Ordner (Pfad → SHA-256). Sie kämen nicht herein; für den
    /// Vergleich gilt die Ordnerseite als gleich dem Stand.
    var unveraendert: [OrdnerKennung: OrdnerUnveraendertAbgelehnt] = [:]
    /// Die Ablehnungen hinter `unveraendert` (für Gründe und Neubeginn).
    var unveraendertAbgelehnt: [OrdnerAbgelehnt] = []

    public init(objekte: [OrdnerKennung: OrdnerObjekt<Dokument>] = [:], abgelehnt: [OrdnerAbgelehnt] = [],
                nichtZugeordnet: [String] = []) {
        self.objekte = objekte
        self.abgelehnt = abgelehnt
        self.nichtZugeordnet = nichtZugeordnet
    }
}

/// Eine abgelehnte Fassung im Ordner, die gegenüber dem Stand unverändert ist.
nonisolated struct OrdnerUnveraendertAbgelehnt: Sendable, Equatable {
    /// Hauptpfad für die Anzeige.
    var pfad: String
    /// Grund der Ablehnung (wirkt nur, wenn die Fassung doch hereinkommen soll).
    var grund: String
    /// Dateien im Ordner: Pfad → SHA-256 (gleich dem Stand).
    var dateien: [String: String]
    /// Dateien des Stands, die im Ordner fehlen (R14): Die App schreibt sie wieder hinaus.
    var fehlend: [String] = []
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
    /// Weicher Verweis (Referenz R9): Fehlt das Ziel — es wird im selben Lauf gelöscht
    /// oder es gibt es weder im Ordner noch in der App —, bleibt das verweisende Objekt
    /// anwendbar; die App bekommt es in `wendeAn` und geht selbst mit dem fehlenden Ziel um
    /// (z. B. Verweis als „verwaist“ halten oder den Abschnitt fallen lassen). Ein Ziel
    /// falscher Art, ein abgelehntes oder ein nicht ausgewähltes neues Ziel wirkt wie bei
    /// einem harten Verweis. Standard: hart.
    public var weich: Bool

    public init(ziel: OrdnerKennung, arten: Set<OrdnerArt> = [], stelle: String, enthaelt: Bool = false,
                weich: Bool = false) {
        self.ziel = ziel
        self.arten = arten
        self.stelle = stelle
        self.enthaelt = enthaelt
        self.weich = weich
    }
}

/// Eine Zeile, die beim Anwenden nur übernommen werden kann, wenn ein anderes Objekt
/// danach in der App steht (Referenz R17): ein harter Verweis oder die Lage auf ein
/// Objekt, das gelöscht werden kann, oder ein Verweis auf ein Objekt, das es nur im
/// Ordner gibt.
public nonisolated struct OrdnerAbhaengigkeit: Sendable, Equatable {
    /// Wann das Ziel nach dem Anwenden fehlt.
    public enum Bedingung: String, Sendable, Equatable {
        /// Das Ziel ist außen gelöscht; es fehlt, wenn „In der App löschen“ gewählt ist.
        case wirdGeloescht
        /// Das Ziel gibt es nur im Ordner (neu bzw. in der App gelöscht); es fehlt, wenn es
        /// nicht übernommen wird.
        case wirdEingelesen
    }

    /// Das Ziel.
    public var ziel: OrdnerKennung
    /// Stelle im Dokument (`OrdnerVerweisAngabe.stelle`, „Lage“ für das Elternobjekt).
    public var stelle: String
    public var bedingung: Bedingung

    public init(ziel: OrdnerKennung, stelle: String, bedingung: Bedingung) {
        self.ziel = ziel
        self.stelle = stelle
        self.bedingung = bedingung
    }
}
