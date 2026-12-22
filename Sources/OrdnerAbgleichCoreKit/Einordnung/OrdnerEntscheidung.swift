//
//  OrdnerEntscheidung.swift
//  OrdnerAbgleichCoreKit
//
//  Entscheidungen je Zeile für Konflikte und Löschungen. Ohne Entscheidung bleibt
//  eine Zeile unberührt. Eine Entscheidung wirkt nur auf die Einordnung, für die sie
//  angeboten wird; alles andere übergeht die Engine.
//

import Foundation

/// Was mit einer Zeile „Konflikt“, „Außen gelöscht“ oder „In der App gelöscht“ geschieht.
public nonisolated enum OrdnerEntscheidung: String, Sendable, Hashable, CaseIterable, Identifiable {
    /// Konflikt: Die Fassung der App wird hinausgeschrieben; die des Ordners wandert in den Papierkorb.
    case appBehalten
    /// Konflikt: Die Fassung des Ordners wird eingelesen wie eine „herein“-Zeile.
    case ordnerUebernehmen
    /// Außen gelöscht: Das Objekt wird in der App gelöscht (nicht rückgängig zu machen).
    case inAppLoeschen
    /// Außen gelöscht: Die App schreibt das Objekt wieder in den Ordner.
    case wiederHinausschreiben
    /// In der App gelöscht: Die Dateien wandern in den Papierkorb-Ordner.
    case imOrdnerEntfernen
    /// In der App gelöscht: Das Objekt wird mit derselben Kennung neu angelegt.
    case wiederEinlesen

    public var id: String { rawValue }

    public var titel: String {
        switch self {
        case .appBehalten: "App behalten"
        case .ordnerUebernehmen: "Ordner übernehmen"
        case .inAppLoeschen: "In der App löschen"
        case .wiederHinausschreiben: "Wieder hinausschreiben"
        case .imOrdnerEntfernen: "Im Ordner entfernen"
        case .wiederEinlesen: "Wieder einlesen"
        }
    }

    /// Erklärung im Auswahlmenü und im Detail.
    /// - Parameter papierkorb: Name des Papierkorb-Ordners (`OrdnerAbgleichKonfiguration.papierkorb`).
    public func erklaerung(papierkorb: String) -> String {
        switch self {
        case .appBehalten:
            "Die Fassung der App überschreibt die im Ordner; die überschriebene Fassung wandert vorher nach \(papierkorb)/."
        case .ordnerUebernehmen:
            "Die Fassung des Ordners wird eingelesen und ersetzt die der App."
        case .inAppLoeschen:
            "Das Objekt wird in der App gelöscht. Das lässt sich nicht rückgängig machen."
        case .wiederHinausschreiben:
            "Die App schreibt das Objekt wieder in den Ordner."
        case .imOrdnerEntfernen:
            "Die Dateien werden nicht gelöscht, sondern nach \(papierkorb)/ verschoben."
        case .wiederEinlesen:
            "Das Objekt wird in der App mit derselben Kennung neu angelegt."
        }
    }

    /// Name eines SF Symbols.
    public var symbol: String {
        switch self {
        case .appBehalten: "iphone"
        case .ordnerUebernehmen: "folder"
        case .inAppLoeschen: "trash"
        case .wiederHinausschreiben: "square.and.arrow.up"
        case .imOrdnerEntfernen: "folder.badge.minus"
        case .wiederEinlesen: "square.and.arrow.down"
        }
    }

    /// Löscht in der App bzw. verschiebt im Ordner in den Papierkorb.
    public var istLoeschung: Bool { self == .inAppLoeschen || self == .imOrdnerEntfernen }

    /// Die Entscheidungen, die eine Zeile anbietet; leer, wenn sie keine braucht.
    /// Dateien ohne Objekt löscht die App nie in ihrem Bestand.
    /// - Parameter istBestandsobjekt: zählt die Art als Objekt des Bestands
    ///   (`OrdnerArtDarstellung.istBestandsobjekt`, `OrdnerAbgleichPlan.darstellung`).
    /// Eine Entscheidung, die die Vorprüfung der App gesperrt hat (`OrdnerPlanZeile.sperrGrund`),
    /// fehlt.
    public static func moeglich(fuer zeile: OrdnerPlanZeile, istBestandsobjekt: Bool) -> [OrdnerEntscheidung] {
        let alle: [OrdnerEntscheidung] = switch zeile.einordnung {
        case .konflikt:
            [.appBehalten, .ordnerUebernehmen]
        case .aussenGeloescht:
            istBestandsobjekt ? [.inAppLoeschen, .wiederHinausschreiben] : [.wiederHinausschreiben]
        case .inAppGeloescht:
            [.imOrdnerEntfernen, .wiederEinlesen]
        default:
            []
        }
        guard let gesperrt = gesperrte(fuer: zeile) else { return alle }
        return alle.filter { $0 != gesperrt }
    }

    /// Die Entscheidung, die `OrdnerPlanZeile.sperrGrund` sperrt: „Ordner übernehmen“
    /// (Konflikt), „In der App löschen“ (außen gelöscht) bzw. „Wieder einlesen“ (in der
    /// App gelöscht); `nil` ohne Sperre.
    public static func gesperrte(fuer zeile: OrdnerPlanZeile) -> OrdnerEntscheidung? {
        guard zeile.sperrGrund != nil else { return nil }
        return switch zeile.einordnung {
        case .konflikt: .ordnerUebernehmen
        case .aussenGeloescht: .inAppLoeschen
        case .inAppGeloescht: .wiederEinlesen
        default: nil
        }
    }

    /// Wie oben, mit der Darstellung aus dem Plan.
    public static func moeglich(fuer zeile: OrdnerPlanZeile, in plan: OrdnerAbgleichPlan) -> [OrdnerEntscheidung] {
        moeglich(fuer: zeile, istBestandsobjekt: plan.darstellung(zeile.art).istBestandsobjekt)
    }
}

/// Die Entscheidungen eines Anwendens.
public nonisolated struct OrdnerEntscheidungen: Sendable, Equatable {
    public var je: [OrdnerKennung: OrdnerEntscheidung]
    /// Liegt die Massenlösch-Warnung vor, wendet die Engine „In der App löschen“ nur
    /// an, wenn das ausdrücklich bestätigt wurde.
    public var massenLoeschungBestaetigt: Bool

    public static let keine = OrdnerEntscheidungen()

    public init(_ je: [OrdnerKennung: OrdnerEntscheidung] = [:], massenLoeschungBestaetigt: Bool = false) {
        self.je = je
        self.massenLoeschungBestaetigt = massenLoeschungBestaetigt
    }

    public subscript(_ kennung: OrdnerKennung) -> OrdnerEntscheidung? { je[kennung] }

    /// Nur Entscheidungen, die die Zeile im Plan anbietet.
    public func gueltig(fuer plan: OrdnerAbgleichPlan) -> [OrdnerKennung: OrdnerEntscheidung] {
        je.filter { kennung, entscheidung in
            guard let zeile = plan.zeile(kennung) else { return false }
            return OrdnerEntscheidung.moeglich(fuer: zeile, in: plan).contains(entscheidung)
        }
    }

    public func kennungen(_ entscheidung: OrdnerEntscheidung, in plan: OrdnerAbgleichPlan) -> Set<OrdnerKennung> {
        Set(gueltig(fuer: plan).filter { $0.value == entscheidung }.keys)
    }
}

// MARK: - Neubeginn und Schutz vor Massenlöschung

/// Leerer Ordner = Neubeginn; viele fehlende Objekte = Warnung (E5).
public nonisolated enum OrdnerNeubeginn {

    /// Der Ordner enthält kein Objekt des Bestands, nichts Abgelehntes (außer Dateien
    /// ohne Objekt) und keine nicht zugeordnete Datei.
    static func ordnerIstLeer<D>(_ ordner: OrdnerLeseErgebnis<D>, istBestandsobjekt: (OrdnerArt) -> Bool) -> Bool {
        !ordner.objekte.values.contains { istBestandsobjekt($0.art) }
            && !ordner.abgelehnt.contains { $0.art.map(istBestandsobjekt) ?? true }
            && ordner.unveraendertAbgelehnt.isEmpty
            && ordner.nichtZugeordnet.isEmpty
    }

    /// Leerer Ordner bei einem Stand, der Objekte des Bestands kennt: Der Stand wird
    /// für diesen Lauf verworfen.
    static func istNeubeginn<D>(ordner: OrdnerLeseErgebnis<D>, stand: OrdnerAbgleichStand?,
                                istBestandsobjekt: (OrdnerArt) -> Bool) -> Bool {
        guard let stand else { return false }
        return stand.objekte.values.contains { istBestandsobjekt($0.art) }
            && ordnerIstLeer(ordner, istBestandsobjekt: istBestandsobjekt)
    }

    /// Hinweis zum Neubeginn.
    public static func hinweis(standVom zeitpunkt: Date) -> String {
        "Der Ordner ist leer – der gemerkte Stand vom \(zeitpunkt.formatted(date: .abbreviated, time: .shortened)) wurde verworfen, der Bestand wird neu hinausgeschrieben."
    }

    /// Warnung, wenn mehr als die Hälfte der im Stand bekannten Objekte, mindestens
    /// `mindestens`, im Ordner fehlen. Solche Löschungen werden nie ohne ausdrückliche
    /// Bestätigung angewendet.
    public static func loeschWarnung(aussenGeloescht n: Int, bekannt m: Int, mindestens: Int = 20) -> String? {
        guard n >= mindestens, n * 2 > m else { return nil }
        return "\(n) von \(OrdnerZahlwort.anzahl(m, "Objekt", "Objekten")) \(n == 1 ? "fehlt" : "fehlen") im Ordner – wurde der Ordner geleert oder ersetzt? Sie gelten als außen gelöscht und bleiben ohne Entscheidung in der App und im Ordner unangetastet; „Alle: In der App löschen“ ist gesperrt, jedes einzelne Löschen braucht eine eigene Bestätigung. Soll der Ordner neu beschrieben werden: „Neu beginnen…“ wählen (oder den Ordner ganz leeren)."
    }
}

// MARK: - Was beim Anwenden nicht übernommen würde (R17)

/// Eine Zeile, die eingelesen werden soll, beim Anwenden aber nicht übernommen werden
/// kann, weil ein Objekt fehlen wird, an dem sie hängt (Referenz R17).
public nonisolated struct OrdnerNichtUebernommen: Sendable, Equatable {
    /// Die Zeile.
    public var kennung: OrdnerKennung
    /// Die Ursachen: Objekte, die danach fehlen.
    public var wegen: [OrdnerKennung]
    /// Klartext für Vorschau und Ergebnis, z. B. „Wird nicht übernommen, solange Notiz
    /// „Zweite“ in der App gelöscht wird (siehe).“
    public var grund: String

    public init(kennung: OrdnerKennung, wegen: [OrdnerKennung], grund: String) {
        self.kennung = kennung
        self.wegen = wegen
        self.grund = grund
    }
}

public nonisolated extension OrdnerAbgleichPlan {

    /// Kennungen, die bei dieser Auswahl und diesen Entscheidungen eingelesen werden
    /// sollen: gewählte „herein“-Zeilen, „Ordner übernehmen“, „Wieder einlesen“.
    func einzulesen(auswahl: Set<OrdnerKennung>, entscheidungen: OrdnerEntscheidungen) -> Set<OrdnerKennung> {
        let gueltig = entscheidungen.gueltig(fuer: self)
        var ergebnis = Set(zeilen.filter { $0.istWaehlbar && auswahl.contains($0.kennung) }.map(\.kennung))
        for (kennung, entscheidung) in gueltig where entscheidung == .ordnerUebernehmen || entscheidung == .wiederEinlesen {
            ergebnis.insert(kennung)
        }
        return ergebnis
    }

    /// Was bei dieser Auswahl und diesen Entscheidungen eingelesen werden soll, aber nicht
    /// übernommen werden kann (R17): Eine Zeile hängt (`OrdnerPlanZeile.haengtAn`) an einem
    /// Objekt, das „In der App löschen“ entfernt oder das es nur im Ordner gibt und das
    /// nicht übernommen wird — auch, weil es selbst nicht übernommen werden kann
    /// (Fixpunkt). Die Vorschau zeigt diese Zeilen, die Engine überspringt genau sie.
    func nichtUebernommen(auswahl: Set<OrdnerKennung>, entscheidungen: OrdnerEntscheidungen)
        -> [OrdnerKennung: OrdnerNichtUebernommen] {
        guard zeilen.contains(where: { !$0.haengtAn.isEmpty }) else { return [:] }
        return nichtUebernommen(einzulesen: einzulesen(auswahl: auswahl, entscheidungen: entscheidungen),
                                geloescht: entscheidungen.kennungen(.inAppLoeschen, in: self))
    }

    /// Wie oben, mit den einzulesenden und den in der App zu löschenden Kennungen.
    func nichtUebernommen(einzulesen: Set<OrdnerKennung>, geloescht: Set<OrdnerKennung>)
        -> [OrdnerKennung: OrdnerNichtUebernommen] {
        let abhaengige = zeilen.filter { !$0.haengtAn.isEmpty && einzulesen.contains($0.kennung) }
        guard !abhaengige.isEmpty else { return [:] }
        var titel: [OrdnerKennung: String] = [:]
        let ziele = Set(abhaengige.flatMap { $0.haengtAn.map(\.ziel) })
        for zeile in zeilen where ziele.contains(zeile.kennung) {
            titel[zeile.kennung] = "\(darstellung(zeile.art).bezeichnung) „\(zeile.titel)“"
        }
        var ergebnis: [OrdnerKennung: OrdnerNichtUebernommen] = [:]
        var geaendert = true
        while geaendert {
            geaendert = false
            for zeile in abhaengige where ergebnis[zeile.kennung] == nil {
                var wegen: [OrdnerKennung] = []
                var saetze: [String] = []
                for abhaengigkeit in zeile.haengtAn {
                    let ziel = abhaengigkeit.ziel
                    let name = titel[ziel] ?? ziel.text
                    switch abhaengigkeit.bedingung {
                    case .wirdGeloescht where geloescht.contains(ziel):
                        saetze.append("solange \(name) in der App gelöscht wird (\(abhaengigkeit.stelle))")
                    case .wirdEingelesen where !einzulesen.contains(ziel):
                        saetze.append("solange \(name) nicht übernommen wird (\(abhaengigkeit.stelle))")
                    case .wirdEingelesen where ergebnis[ziel] != nil:
                        saetze.append("weil \(name) nicht übernommen werden kann (\(abhaengigkeit.stelle))")
                    default:
                        continue
                    }
                    if !wegen.contains(ziel) { wegen.append(ziel) }
                }
                guard !saetze.isEmpty else { continue }
                ergebnis[zeile.kennung] = OrdnerNichtUebernommen(
                    kennung: zeile.kennung, wegen: wegen,
                    grund: "Wird nicht übernommen, " + saetze.joined(separator: " und ") + ".")
                geaendert = true
            }
        }
        return ergebnis
    }
}
