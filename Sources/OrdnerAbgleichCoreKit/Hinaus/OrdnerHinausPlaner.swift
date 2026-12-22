//
//  OrdnerHinausPlaner.swift
//  OrdnerAbgleichCoreKit
//
//  Hinausschreiben nach dem Plan (inkrementell über den Stand).
//
//  Geschrieben wird, was laut Plan „hinaus“, „unverändert“ oder „nicht übernommen“
//  ist, dazu jedes eingelesene Objekt — so kommen von der App vergebene Kennungen in
//  die Dateien. **Unangetastet** bleiben Konflikte, Löschungen, Abgelehntes und nicht
//  ausgewählte „herein“-Zeilen: Ihre Dateien im Ordner werden weder überschrieben noch
//  entfernt, und sie behalten ihren Stand-Eintrag. Teilen sie eine Datei mit anderen
//  Objekten (E6), bleibt die ganze Datei unverändert, und die anderen Objekte gelten
//  als blockiert.
//
//  Liegt ein Objekt jetzt an einem anderen Pfad, entfernt die App die Dateien des
//  alten Pfads, wenn sie von ihr stammen und unverändert sind (laut Stand) oder eben
//  eingelesen wurden. Entfernen heißt: in den Papierkorb-Ordner verschieben. Eine alte
//  Datei mit dem Inhalt einer neu zu schreibenden wird verschoben statt kopiert.
//
//  Geteilte Dateien (R12 in `docs/referenz/ordner-abgleich.md`): Entfernt wird nur,
//  was kein Objekt des neuen Abbilds mehr nennt und was nicht geschützt ist. Liegt
//  eine geschützte Datei schon mit dem Inhalt im Ordner, den ein anderes Objekt
//  schreiben will, ist nichts zu tun — das Objekt gilt nicht als blockiert.
//

import Foundation

/// Entscheidungen, soweit sie das Hinausschreiben betreffen.
nonisolated struct OrdnerHinausEntscheide: Sendable, Equatable {
    /// Konflikt „App behalten“ und außen gelöscht „Wieder hinausschreiben“: Die Fassung
    /// der App wird geschrieben; was am Pfad liegt, wandert vorher in den Papierkorb.
    var hinausErzwungen: Set<OrdnerKennung> = []
    /// In der App gelöscht „Im Ordner entfernen“.
    var imOrdnerEntfernen: Set<OrdnerKennung> = []
    /// Außen gelöscht „In der App löschen“, tatsächlich gelöscht.
    var inAppGeloescht: Set<OrdnerKennung> = []

    static let keine = OrdnerHinausEntscheide()
}

/// Was beim Hinausschreiben geschieht — gerechnet, noch nicht ausgeführt.
nonisolated struct OrdnerHinausAuftrag: Sendable {
    /// Pfad → Inhalt. Tatsächlich geschrieben wird nur Neues und Geändertes.
    var schreiben: [String: OrdnerDateiInhalt] = [:]
    /// Alte Dateien, die entfernt werden dürfen: Pfad → SHA-256, den die Datei beim
    /// Entfernen noch haben muss. Entfernen heißt: in den Papierkorb.
    var entfernen: [String: String] = [:]
    /// Dateien entschiedener Löschungen („Im Ordner entfernen“): Pfad → erwarteter SHA-256.
    var imOrdnerEntfernen: [String: String] = [:]
    /// Pfade, deren vorhandene Fassung vor dem Überschreiben in den Papierkorb kopiert wird.
    var sichern: Set<String> = []
    /// Unterordner des Papierkorbs für diesen Lauf.
    var papierkorb: String = ""
    /// Alle Pfade des Abbilds (für „überzählig“).
    var abbildPfade: Set<String> = []
    /// Ordner, die vollständig der App gehören.
    var appVerwalteteOrdner: [String] = []
    /// Hash jeder Datei im Ordner beim Lesen: Überschrieben wird nur, was seitdem
    /// unverändert ist.
    var gelesen: [String: String] = [:]
    /// Objekte (Kennung in der App), deren Dateien vollständig im Auftrag stehen.
    var vollstaendig: Set<OrdnerKennung> = []
    /// Unangetastete Zeilen (Kennung im Plan) — sie behalten ihren Stand-Eintrag.
    var geschuetzt: Set<OrdnerKennung> = []
    /// Objekte, von denen nicht alles geschrieben werden konnte — sie behalten ihren
    /// Stand-Eintrag.
    var blockiert: Set<OrdnerKennung> = []
    /// Dateien je Objekt des neuen Abbilds (für Blockaden beim Ausführen).
    var objektPfade: [OrdnerKennung: Set<String>] = [:]
    var hinweise: [String] = []
}

nonisolated enum OrdnerHinausPlaner {

    private static func schluessel(_ pfad: String) -> String { OrdnerNamen.vergleichsschluessel(pfad) }

    /// Rechnet den Auftrag.
    /// - Parameters:
    ///   - abbild: das Abbild **nach** dem Einlesen (mit Manifest).
    ///   - neu: dieses Abbild, gelesen.
    ///   - rechnung: der angewendete Plan samt Ordnerseite und Stand.
    ///   - eingelesen: angewendete Zeilen und vergebene Kennungen.
    ///   - entscheide: Entscheidungen zu Konflikten und Löschungen.
    ///   - bezeichnung: Bezeichnung einer Art für Hinweise.
    static func plane<Dokument: Sendable>(abbild: OrdnerAbbild, neu: OrdnerLeseErgebnis<Dokument>,
                                          rechnung: OrdnerRechnung<Dokument>, eingelesen: OrdnerEinleseErgebnis,
                                          entscheide: OrdnerHinausEntscheide = .keine,
                                          bezeichnung: (OrdnerArt) -> String) -> OrdnerHinausAuftrag {
        var auftrag = OrdnerHinausAuftrag()
        auftrag.abbildPfade = Set(abbild.dateien.keys)
        auftrag.gelesen = rechnung.ordnerDateien.mapValues(\.hash)
        let plan = rechnung.plan
        let stand = rechnung.stand

        // Unangetastet: Abgelehntes, nicht angewendetes „herein“ und Konflikte bzw.
        // Löschungen ohne (wirksame) Entscheidung.
        for zeile in plan.zeilen {
            let k = zeile.kennung
            let angewendet = eingelesen.angewendet.contains(k)
            let frei: Bool
            switch zeile.einordnung {
            case .herein: frei = angewendet
            case .konflikt: frei = angewendet || entscheide.hinausErzwungen.contains(k)
            case .aussenGeloescht: frei = entscheide.hinausErzwungen.contains(k) || entscheide.inAppGeloescht.contains(k)
            case .inAppGeloescht: frei = angewendet || entscheide.imOrdnerEntfernen.contains(k)
            case .abgelehnt: frei = false
            case .unveraendert, .hinaus, .nichtUebernommen: frei = true
            }
            if !frei { auftrag.geschuetzt.insert(k) }
        }
        // Kennung in der App → Kennung im Plan (anders nur bei `ohneKennung`).
        var planKennung: [OrdnerKennung: OrdnerKennung] = [:]
        for kennung in eingelesen.angewendet { planKennung[eingelesen.kennungInApp(kennung)] = kennung }
        var appKennung: [OrdnerKennung: OrdnerKennung] = [:]
        for (app, plan) in planKennung { appKennung[plan] = app }

        // Hash jeder Ordnerdatei beim Lesen, nach Vergleichsschlüssel.
        var gelesenNachSchluessel: [String: (pfad: String, hash: String)] = [:]
        for (pfad, inhalt) in rechnung.ordnerDateien { gelesenNachSchluessel[schluessel(pfad)] = (pfad, inhalt.hash) }

        // Pfade, die geschützten Objekten gehören (im Ordner wie im Abbild — eine
        // gemeinsame Datei bleibt so unverändert) oder abgelehnt sind.
        var geschuetztePfade = Set<String>()
        var geschuetzteOrdner: [String] = []
        for kennung in auftrag.geschuetzt {
            for pfad in (rechnung.ordner.objekte[kennung]?.dateien ?? [:]).keys { geschuetztePfade.insert(schluessel(pfad)) }
            for pfad in (rechnung.ordner.unveraendert[kennung]?.dateien ?? [:]).keys { geschuetztePfade.insert(schluessel(pfad)) }
            for pfad in (neu.objekte[appKennung[kennung] ?? kennung]?.dateien ?? [:]).keys {
                geschuetztePfade.insert(schluessel(pfad))
            }
        }
        var abgelehntePfade = Set<String>()
        for abgelehnt in rechnung.ordner.abgelehnt {
            abgelehntePfade.insert(schluessel(abgelehnt.pfad))
            for pfad in abgelehnt.bereich.pfade { abgelehntePfade.insert(schluessel(pfad)) }
            for ordner in abgelehnt.bereich.ordner { geschuetzteOrdner.append(schluessel(ordner) + "/") }
        }
        geschuetztePfade.formUnion(abgelehntePfade)
        func istGeschuetzt(_ pfad: String) -> Bool {
            let s = schluessel(pfad)
            return geschuetztePfade.contains(s) || geschuetzteOrdner.contains { s.hasPrefix($0) }
        }
        // Eine gemeinsame Datei, die im Ordner fehlt (R8, R14): Schreiben ändert nichts,
        // was ein unangetastetes Objekt dort hat — außer sie liegt im Bereich einer
        // Ablehnung (dort schreibt die App nie).
        func fehltUndIstFrei(_ pfad: String) -> Bool {
            let s = schluessel(pfad)
            return gelesenNachSchluessel[s] == nil && !abgelehntePfade.contains(s)
                && !geschuetzteOrdner.contains { s.hasPrefix($0) }
        }

        // Geteilte Dateien (R12): Eine Datei, die irgendein Objekt des neuen Abbilds
        // nennt, wird nie entfernt — Referenzzählung über alle Objekte, auch über
        // geschützte und blockierte.
        var referenziert = Set<String>()
        for objekt in neu.objekte.values {
            for pfad in objekt.dateien.keys { referenziert.insert(schluessel(pfad)) }
        }
        func darfEntfernen(_ pfad: String) -> Bool {
            !istGeschuetzt(pfad) && !referenziert.contains(schluessel(pfad))
        }

        // Objekte des neuen Abbilds.
        var objektPfade = Set<String>()
        for (kennung, objekt) in neu.objekte {
            for pfad in objekt.dateien.keys { objektPfade.insert(pfad) }
            auftrag.objektPfade[kennung] = Set(objekt.dateien.keys)
            let imPlan = planKennung[kennung] ?? kennung
            if auftrag.geschuetzt.contains(imPlan) { continue }

            var blockiert = false
            for (pfad, inhalt) in objekt.dateien {
                if istGeschuetzt(pfad), !fehltUndIstFrei(pfad) {
                    // Geschützt, aber im Ordner schon genau so (geteilte Datei eines
                    // unangetasteten Objekts): nichts zu schreiben, keine Blockade.
                    if gelesenNachSchluessel[schluessel(pfad)]?.hash == inhalt.hash {
                        auftrag.schreiben[pfad] = inhalt
                        continue
                    }
                    blockiert = true
                    auftrag.hinweise.append("„\(pfad)“ (\(bezeichnung(objekt.art)) „\(objekt.titel)“) wurde nicht geschrieben: Dort liegt ein Objekt, das unangetastet bleibt.")
                    continue
                }
                auftrag.schreiben[pfad] = inhalt
                if entscheide.hinausErzwungen.contains(imPlan) { auftrag.sichern.insert(pfad) }
            }
            if blockiert { auftrag.blockiert.insert(kennung) } else { auftrag.vollstaendig.insert(kennung) }

            // Alte Dateien desselben Objekts im Ordner — auch einer abgelehnten Fassung,
            // die gegenüber dem Stand unverändert ist (R14; sie stammt von der App).
            let eintrag = stand?[imPlan]
            guard let alt = altDateien(imPlan, rechnung: rechnung) else { continue }
            let neueSchluessel = Set(objekt.dateien.keys.map(schluessel))
            let alleStammenVonDerApp: Bool
            switch plan.zeile(imPlan)?.einordnung {
            case .herein?, .nichtUebernommen?, .hinaus(.umbenennen)?:
                // Eingelesen bzw. inhaltlich gleich: Die Dateien sind in der App aufgehoben.
                alleStammenVonDerApp = true
            case .konflikt?, .inAppGeloescht?:
                // Entschieden (eingelesen bzw. „App behalten“): Was am alten Pfad liegt,
                // wandert in den Papierkorb.
                alleStammenVonDerApp = true
            case .hinaus?, .unveraendert?:
                alleStammenVonDerApp = eintrag.map { $0.signaturAlles == (alt.signaturAlles ?? $0.signaturAlles) } ?? false
            default:
                alleStammenVonDerApp = false
            }
            for (pfad, hash) in alt.dateien where !neueSchluessel.contains(schluessel(pfad)) && darfEntfernen(pfad) {
                if alleStammenVonDerApp || eintrag?.dateien[pfad] == hash {
                    auftrag.entfernen[pfad] = hash
                }
            }
            // Dateien, die die App für das Objekt geschrieben hat und die keiner mehr
            // nennt (z. B. ein geteiltes Bild, das außen durch ein neues ersetzt wurde):
            // nur mit unverändertem Hash laut Stand.
            let altSchluessel = Set(alt.dateien.keys.map(schluessel))
            for (pfad, hash) in eintrag?.dateien ?? [:] {
                let s = schluessel(pfad)
                guard !neueSchluessel.contains(s), !altSchluessel.contains(s), darfEntfernen(pfad),
                      let vorhanden = gelesenNachSchluessel[s], vorhanden.hash == hash else { continue }
                auftrag.entfernen[vorhanden.pfad] = hash
            }
        }

        // Beidseitig weg (R16): Ein Objekt des Plans, das weder das neue Abbild noch der
        // Ordner mehr kennt — etwa außen gelöscht und in der App gelöscht, auch als
        // Folgewirkung ohne eigene Entscheidung —, hinterlässt Dateien, die die App für es
        // geschrieben hat und die außerhalb seines Ordners liegen (geteilte Bilder). Sie
        // wandern in den Papierkorb, wenn keiner sie mehr nennt und ihr Hash dem Stand
        // entspricht (R4, R12).
        for zeile in plan.zeilen {
            let k = zeile.kennung
            if case .abgelehnt = zeile.einordnung { continue }
            guard neu.objekte[appKennung[k] ?? k] == nil, rechnung.ordner.objekte[k] == nil,
                  rechnung.ordner.abgelehnteObjekte[k] == nil,
                  rechnung.ordner.unveraendert[k] == nil, let eintrag = stand?[k] else { continue }
            for (pfad, hash) in eintrag.dateien where darfEntfernen(pfad) {
                guard let vorhanden = gelesenNachSchluessel[schluessel(pfad)], vorhanden.hash == hash else { continue }
                auftrag.entfernen[vorhanden.pfad] = hash
            }
        }

        // Dateien ohne eigenes Objekt (Manifest, .gitignore …). Abgelehntes im Abbild
        // wird nie geschrieben.
        let abgelehnteBereiche = neu.abgelehnt.map(\.bereich)
        for (pfad, inhalt) in abbild.dateien where !objektPfade.contains(pfad) {
            if abgelehnteBereiche.contains(where: { $0.enthaelt(pfad) }) { continue }
            if neu.abgelehnt.contains(where: { $0.pfad == pfad }) { continue }
            if istGeschuetzt(pfad) {
                auftrag.hinweise.append("„\(pfad)“ wurde nicht geschrieben: Dort liegt ein Objekt, das unangetastet bleibt.")
                continue
            }
            auftrag.schreiben[pfad] = inhalt
        }

        // „Im Ordner entfernen“: alle Dateien des Objekts in den Papierkorb. Eine Datei,
        // die zugleich neu geschrieben wird (gemeinsame Datei), wird vorher gesichert.
        for kennung in entscheide.imOrdnerEntfernen.sorted() {
            guard let alt = altDateien(kennung, rechnung: rechnung) else { continue }
            for (pfad, hash) in alt.dateien where darfEntfernen(pfad) {
                auftrag.imOrdnerEntfernen[pfad] = hash
            }
        }

        // Was zugleich geschrieben wird, wird nicht entfernt.
        let schreibSchluessel = Set(auftrag.schreiben.keys.map(schluessel))
        for pfad in auftrag.imOrdnerEntfernen.keys where schreibSchluessel.contains(schluessel(pfad)) {
            auftrag.sichern.insert(pfad)
        }
        auftrag.entfernen = auftrag.entfernen.filter { !schreibSchluessel.contains(schluessel($0.key)) }
        auftrag.imOrdnerEntfernen = auftrag.imOrdnerEntfernen.filter { !schreibSchluessel.contains(schluessel($0.key)) }
        for pfad in auftrag.imOrdnerEntfernen.keys { auftrag.entfernen.removeValue(forKey: pfad) }
        auftrag.hinweise = Array(Set(auftrag.hinweise)).sorted()
        return auftrag
    }

    /// Dateien eines Objekts im Ordner (Pfad → SHA-256) und seine Signatur „alles“; bei
    /// einer unveränderten abgelehnten Fassung (R14) die Dateien ohne Signatur — sie
    /// entspricht dem Stand.
    private static func altDateien<Dokument>(_ kennung: OrdnerKennung, rechnung: OrdnerRechnung<Dokument>)
        -> (dateien: [String: String], signaturAlles: String?)? {
        if let alt = rechnung.ordner.objekte[kennung] { return (alt.dateien.mapValues(\.hash), alt.signaturAlles) }
        if let alt = rechnung.ordner.unveraendert[kennung] { return (alt.dateien, nil) }
        return nil
    }
}
