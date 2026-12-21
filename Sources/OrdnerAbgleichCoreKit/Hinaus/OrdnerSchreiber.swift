//
//  OrdnerSchreiber.swift
//  OrdnerAbgleichCoreKit
//
//  Führt einen Auftrag aus, abseits des MainActors und koordiniert:
//  - schreibt nur Neues und Geändertes;
//  - überschreibt eine Datei nur, wenn sie seit dem Lesen unverändert ist (Hash);
//  - verschiebt statt zu kopieren, wo eine alte Datei denselben Inhalt hat;
//  - entfernt nie endgültig, sondern verschiebt in `<papierkorb>/<Lauf>/<Pfad>`, und
//    nur, wenn die Datei noch den erwarteten Hash hat;
//  - sichert überschriebene Fassungen entschiedener Konflikte vorher in den Papierkorb;
//  - räumt leer gewordene Ordner weg.
//  Einzige Ausnahme vom Papierkorb: Ordner, die ausdrücklich der App gehören
//  (`OrdnerAbgleichKonfiguration.appVerwalteteOrdner`).
//

import Foundation

nonisolated enum OrdnerSchreiber {

    /// Abstand der Fortschrittsmeldungen in Dateien.
    static let meldeAbstand = 100

    private static func s(_ pfad: String) -> String { OrdnerNamen.vergleichsschluessel(pfad) }

    static func fuehreAus(_ auftrag: OrdnerHinausAuftrag, in ablage: some OrdnerAblage, regeln: OrdnerLeseRegeln,
                          fortschritt: OrdnerFortschrittMelder?) throws -> OrdnerSchreibErgebnis {
        try ablage.koordiniert(regeln) { zugriff in
            try fuehreAus(auftrag, zugriff: zugriff, fortschritt: fortschritt)
        }
    }

    private static func fuehreAus(_ auftrag: OrdnerHinausAuftrag, zugriff z: any OrdnerAblageZugriff,
                                  fortschritt: OrdnerFortschrittMelder?) throws -> OrdnerSchreibErgebnis {
        var soll: [String: OrdnerDateiInhalt] = [:]
        for (pfad, inhalt) in auftrag.schreiben { soll[pfad.precomposedStringWithCanonicalMapping] = inhalt }
        var vorhanden: [String: String] = [:]
        for pfad in try z.vorhandeneDateien() { vorhanden[s(pfad)] = pfad }
        var ergebnis = OrdnerSchreibErgebnis()
        var weg = Set<String>()
        var gelesen: [String: String] = [:]
        for (pfad, hash) in auftrag.gelesen { gelesen[s(pfad)] = hash }

        /// Ziel im Papierkorb; gibt es den Pfad dort schon, mit Zähler.
        func papierkorbZiel(_ pfad: String) -> String {
            var ziel = auftrag.papierkorb + "/" + pfad
            var zaehler = 2
            while z.existiert(ziel) {
                ziel = auftrag.papierkorb + "/" + pfad + " ~\(zaehler)"
                zaehler += 1
            }
            return ziel
        }
        /// Verschiebt (bzw. kopiert) eine Datei in den Papierkorb des Laufs.
        func wegraeumen(_ pfad: String, kopieren: Bool = false) throws {
            let ziel = papierkorbZiel(pfad)
            if kopieren {
                try z.kopiere(von: pfad, nach: ziel)
            } else {
                try z.verschiebe(von: pfad, nach: ziel)
            }
            ergebnis.papierkorb = auftrag.papierkorb
        }
        let sichernSchluessel = Set(auftrag.sichern.map(s))

        // Verschiebe-Kandidaten: alte Dateien nach Inhalt.
        var kandidaten: [String: [String]] = [:]
        for (pfad, hash) in auftrag.entfernen.sorted(by: { $0.key < $1.key }) {
            if let echt = vorhanden[s(pfad)] { kandidaten[hash, default: []].append(echt) }
        }

        let gesamt = soll.count
        fortschritt?(OrdnerFortschritt(abschnitt: .schreiben, erledigt: 0, gesamt: gesamt))
        for (index, pfad) in soll.keys.sorted().enumerated() {
            if index > 0, index % meldeAbstand == 0 {
                fortschritt?(OrdnerFortschritt(abschnitt: .schreiben, erledigt: index, gesamt: gesamt))
            }
            guard let inhalt = soll[pfad] else { continue }
            if let echt = vorhanden[s(pfad)] {
                let beimLesen = gelesen[s(pfad)]
                // Beim Lesen gleich und seither nicht verändert: nichts zu tun.
                if beimLesen == inhalt.hash {
                    ergebnis.unveraendert += 1
                    continue
                }
                let jetzt = try z.hash(echt)
                if jetzt == inhalt.hash {
                    ergebnis.unveraendert += 1
                    continue
                }
                // Seit dem Lesen geändert (oder neu hinzugekommen): nicht überschreiben.
                guard let beimLesen, beimLesen == jetzt else {
                    ergebnis.hinweise.append("„\(echt)“ wurde seit dem Lesen geändert und deshalb nicht überschrieben.")
                    ergebnis.nichtGeschrieben.append(pfad)
                    continue
                }
                if sichernSchluessel.contains(s(pfad)) {
                    try wegraeumen(echt, kopieren: true)
                    ergebnis.gesichert.append(echt)
                }
                if echt != pfad {
                    // Nur Schreibweise anders (Groß/klein): unter dem neuen Namen ablegen.
                    try wegraeumen(echt)
                    vorhanden.removeValue(forKey: s(pfad))
                }
            } else if !kandidaten.isEmpty, let alt = try verschiebbar(inhalt.hash, aus: &kandidaten, zugriff: z) {
                try z.verschiebe(von: alt, nach: pfad)
                vorhanden.removeValue(forKey: s(alt))
                vorhanden[s(pfad)] = pfad
                weg.insert(alt)
                ergebnis.verschoben.append(OrdnerVerschiebung(von: alt, nach: pfad))
                continue
            }
            try z.schreibe(inhalt, nach: pfad)
            vorhanden[s(pfad)] = pfad
            ergebnis.geschrieben.append(pfad)
        }
        fortschritt?(OrdnerFortschritt(abschnitt: .schreiben, erledigt: gesamt, gesamt: gesamt))

        // Alte Dateien und entschiedene Löschungen in den Papierkorb — nur mit dem
        // erwarteten Inhalt.
        func raeumeWeg(_ liste: [String: String]) throws -> [String] {
            var erledigt: [String] = []
            for (pfad, hash) in liste.sorted(by: { $0.key < $1.key }) where !weg.contains(pfad) {
                guard let echt = vorhanden[s(pfad)] else { continue }
                guard try z.hash(echt) == hash else {
                    ergebnis.hinweise.append("„\(echt)“ wurde seit dem Lesen geändert und deshalb nicht entfernt.")
                    continue
                }
                try wegraeumen(echt)
                vorhanden.removeValue(forKey: s(echt))
                weg.insert(echt)
                erledigt.append(echt)
            }
            return erledigt
        }
        ergebnis.entfernt = try raeumeWeg(auftrag.entfernen)
        ergebnis.imOrdnerEntfernt = try raeumeWeg(auftrag.imOrdnerEntfernen)

        // Ordner der App ersetzen, Überzähliges melden.
        let sollSchluessel = Set(soll.keys.map(s))
        let abbildSchluessel = Set(auftrag.abbildPfade.map(s))
        for (schluessel, pfad) in vorhanden.sorted(by: { $0.value < $1.value }) {
            if auftrag.appVerwalteteOrdner.contains(where: { pfad.hasPrefix($0) }) {
                guard !sollSchluessel.contains(schluessel) else { continue }
                try z.entferne(pfad)
                weg.insert(pfad)
                ergebnis.verwalteteEntfernt.append(pfad)
            } else if !abbildSchluessel.contains(schluessel) {
                ergebnis.ueberzaehlig.append(pfad)
            }
        }

        var ordner = Set<String>()
        for pfad in weg {
            var aktuell = OrdnerPfad.ordner(von: pfad)
            while !aktuell.isEmpty {
                ordner.insert(aktuell)
                aktuell = OrdnerPfad.ordner(von: aktuell)
            }
        }
        z.raeumeLeereOrdnerAuf(ordner)
        ergebnis.geschrieben.sort()
        ergebnis.entfernt.sort()
        ergebnis.imOrdnerEntfernt.sort()
        ergebnis.gesichert.sort()
        ergebnis.verschoben.sort { $0.von < $1.von }
        return ergebnis
    }

    /// Eine alte Datei mit genau diesem Inhalt, die noch so vorliegt.
    private static func verschiebbar(_ hash: String, aus kandidaten: inout [String: [String]],
                                     zugriff z: any OrdnerAblageZugriff) throws -> String? {
        guard var liste = kandidaten[hash] else { return nil }
        defer { kandidaten[hash] = liste.isEmpty ? nil : liste }
        while !liste.isEmpty {
            let pfad = liste.removeFirst()
            if (try? z.hash(pfad)) == hash { return pfad }
        }
        return nil
    }
}
