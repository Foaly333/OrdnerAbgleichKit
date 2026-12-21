//
//  OrdnerErgebnisse.swift
//  OrdnerAbgleichCoreKit
//
//  Fehler, Ergebnisse und Fortschritt der Engine.
//

import Foundation

// MARK: - Fehler

/// Fehler des Abgleichs — mit verständlicher deutscher Meldung.
public nonisolated enum OrdnerAbgleichFehler: LocalizedError, Equatable, Sendable {
    case ordnerZugriff(String)
    case keinOrdner(pfad: String)
    /// Das Abbild der App ließ sich nicht bauen.
    case abbildFehlgeschlagen(String)
    case lesenFehlgeschlagen(pfad: String, detail: String)
    case schreibenFehlgeschlagen(pfad: String, detail: String)
    case formatVersionZuNeu(gefunden: Int, unterstuetzt: Int)
    /// Ordner oder Bestand haben sich seit der Vorschau geändert.
    case planVeraltet
    /// Das Einlesen ist gescheitert; der Bestand ist unverändert.
    case einlesenFehlgeschlagen(String)
    /// Massenlösch-Warnung ohne ausdrückliche Bestätigung des Löschens in der App.
    case loeschungNichtBestaetigt(anzahl: Int)

    public var errorDescription: String? {
        switch self {
        case .ordnerZugriff(let detail):
            "Kein Zugriff auf den Abgleichsordner: \(detail)"
        case .keinOrdner(let pfad):
            "„\(pfad)“ ist kein Ordner."
        case .abbildFehlgeschlagen(let detail):
            "Der Bestand konnte nicht abgebildet werden: \(detail)"
        case .lesenFehlgeschlagen(let pfad, let detail):
            "„\(pfad)“ konnte nicht gelesen werden: \(detail)"
        case .schreibenFehlgeschlagen(let pfad, let detail):
            "„\(pfad)“ konnte nicht geschrieben werden: \(detail)"
        case .formatVersionZuNeu(let gefunden, let unterstuetzt):
            "Der Ordner hat Formatversion \(gefunden); diese App kennt nur bis \(unterstuetzt). Bitte die App aktualisieren."
        case .planVeraltet:
            "Ordner oder Bestand haben sich seit der Vorschau geändert. Es wurde nichts angewendet — bitte den Abgleich neu planen."
        case .einlesenFehlgeschlagen(let detail):
            "Das Einlesen ist gescheitert; der Bestand ist unverändert. \(detail)"
        case .loeschungNichtBestaetigt(let anzahl):
            "Im Ordner fehlt ein großer Teil der Objekte. \(OrdnerZahlwort.anzahl(anzahl, "Löschung", "Löschungen")) in der App \(anzahl == 1 ? "wurde" : "wurden") nicht ausdrücklich bestätigt — es wurde nichts angewendet."
        }
    }
}

// MARK: - Zahlwort

/// Anzahl mit Einzahl oder Mehrzahl („1 Datei“, „3 Dateien“) für Meldungen.
nonisolated enum OrdnerZahlwort {
    static func anzahl(_ n: Int, _ einzahl: String, _ mehrzahl: String) -> String {
        "\(n) \(n == 1 ? einzahl : mehrzahl)"
    }
}

// MARK: - Fortschritt

/// Abschnitt eines Laufs.
public nonisolated enum OrdnerAbschnitt: Sendable, Equatable {
    /// Das Abbild des Bestands entsteht.
    case bestand
    /// Der Ordner wird gelesen, geprüft und eingeordnet.
    case ordner
    /// Die App übernimmt Objekte.
    case einlesen
    /// Dateien werden verglichen und geschrieben.
    case schreiben
}

/// Stand eines Laufs.
public nonisolated struct OrdnerFortschritt: Equatable, Sendable {
    public var abschnitt: OrdnerAbschnitt
    /// Beim Schreiben: bereits verglichene bzw. geschriebene Dateien.
    public var erledigt: Int
    /// Beim Schreiben: Dateien insgesamt; sonst 0.
    public var gesamt: Int

    public init(abschnitt: OrdnerAbschnitt, erledigt: Int = 0, gesamt: Int = 0) {
        self.abschnitt = abschnitt
        self.erledigt = erledigt
        self.gesamt = gesamt
    }
}

/// Meldet den Fortschritt; kann aus jedem Thread gerufen werden.
public typealias OrdnerFortschrittMelder = @Sendable (OrdnerFortschritt) -> Void

// MARK: - Ergebnisse

/// Eine verschobene Datei.
public nonisolated struct OrdnerVerschiebung: Sendable, Equatable {
    public var von: String
    public var nach: String

    public init(von: String, nach: String) {
        self.von = von
        self.nach = nach
    }
}

/// Ergebnis des Hinausschreibens („In Ordner schreiben“ bzw. nach dem Anwenden).
public nonisolated struct OrdnerSchreibErgebnis: Equatable, Sendable {
    /// Neu angelegte oder inhaltlich geänderte Dateien (sortiert).
    public var geschrieben: [String] = []
    /// Dateien, deren Inhalt schon stimmte.
    public var unveraendert = 0
    /// Dateien im Ordner ohne Gegenstück im Abbild — bleiben liegen (sortiert).
    public var ueberzaehlig: [String] = []
    /// Endgültig entfernte Dateien in Ordnern, die der App gehören.
    public var verwalteteEntfernt: [String] = []
    /// Dateien eines alten Pfads, in den Papierkorb verschoben (sortiert).
    public var entfernt: [String] = []
    /// Dateien entschiedener Löschungen („Im Ordner entfernen“), im Papierkorb (sortiert).
    public var imOrdnerEntfernt: [String] = []
    /// Überschriebene Fassungen, vorher in den Papierkorb kopiert (sortiert).
    public var gesichert: [String] = []
    /// Nicht geschrieben, weil sich die Datei seit dem Lesen geändert hat.
    public var nichtGeschrieben: [String] = []
    /// Unterordner des Papierkorbs, in den dieser Lauf etwas gelegt hat.
    public var papierkorb: String?
    /// Statt neu zu schreiben verschoben (außen umbenannt), nach `von` sortiert.
    public var verschoben: [OrdnerVerschiebung] = []
    /// Unangetastete Objekte: Konflikte, Löschungen, Abgelehntes, nicht übernommene Zeilen.
    public var unangetastet = 0
    /// `unangetastet`, aufgeschlüsselt nach Einordnung.
    public var unangetastetNachGrund: [OrdnerUnangetastetGrund: Int] = [:]
    public var hinweise: [String] = []

    public init() {}
}

/// Ein ausgewähltes Objekt, das nicht übernommen (oder nicht gelöscht) wurde.
public nonisolated struct OrdnerUebersprungen: Sendable, Equatable {
    public var kennung: OrdnerKennung
    public var art: OrdnerArt
    public var titel: String
    public var grund: String
}

/// Was beim Einlesen geschah.
public nonisolated struct OrdnerEinleseErgebnis: Sendable, Equatable {
    /// Neu angelegt (Kennung in der App, bei `ohneKennung` die vergebene).
    public var neu: [OrdnerKennung] = []
    /// Geändert, Lage gleich.
    public var geaendert: [OrdnerKennung] = []
    /// Verschoben (ggf. zugleich geändert).
    public var verschoben: [OrdnerKennung] = []
    /// In der App gelöscht.
    public var geloescht: [OrdnerKennung] = []
    /// Ausgewählt, aber nicht angewendet — mit Grund.
    public var uebersprungen: [OrdnerUebersprungen] = []
    /// Angewendete Zeilen in der Kennung des Plans (bei `ohneKennung` die vorläufige).
    public var angewendet: Set<OrdnerKennung> = []
    /// Vorläufige Kennung → von der App vergebene.
    public var vergebeneKennungen: [OrdnerKennung: OrdnerKennung] = [:]
    public var hinweise: [String] = []

    public init() {}

    /// Kennung eines angewendeten Objekts in der App.
    public func kennungInApp(_ kennung: OrdnerKennung) -> OrdnerKennung {
        vergebeneKennungen[kennung] ?? kennung
    }
}

/// Ergebnis „Abgleich anwenden“.
public nonisolated struct OrdnerAnwendeErgebnis: Equatable, Sendable {
    public var eingelesen = OrdnerEinleseErgebnis()
    /// Das Hinausschreiben danach.
    public var hinaus = OrdnerSchreibErgebnis()
    /// Konflikte mit Entscheidung.
    public var konflikteEntschieden = 0
    /// Löschungen mit Entscheidung (auch „wieder hinausschreiben/einlesen“).
    public var loeschungenEntschieden = 0
    /// Offen gebliebene Konflikte — ohne Entscheidung.
    public var offeneKonflikte = 0
    /// Offen gebliebene Löschungen — ohne Entscheidung.
    public var offeneLoeschungen = 0
    public var abgelehnt = 0
    /// „herein“-Zeilen, die nicht ausgewählt waren.
    public var nichtAusgewaehlt = 0
    public var hinweise: [String] = []

    public init() {}

    /// Dateien, die dieser Lauf in den Papierkorb verschoben bzw. kopiert hat.
    public var inPapierkorb: Int { hinaus.entfernt.count + hinaus.imOrdnerEntfernt.count + hinaus.gesichert.count }
}
