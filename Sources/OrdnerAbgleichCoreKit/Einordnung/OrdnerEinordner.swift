//
//  OrdnerEinordner.swift
//  OrdnerAbgleichCoreKit
//
//  Einordnung je Kennung aus App (A), Ordner (O) und Stand (S) — der Dreiwegevergleich
//  als reine Funktion (E5). Verglichen wird für „herein“ und „Konflikt“ die lesbare
//  Signatur, für „hinaus“ die volle. Weicht außen nur ab, was nicht zurückgelesen wird,
//  ist das „nicht übernommen“: Die App schreibt ihren Stand zurück.
//
//  Dazu das Lesen mit den Prüfungen des Kits (doppelte Kennungen, Verweise, Ringe) und
//  das Rechnen eines Plans.
//

import Foundation

// MARK: - Einordner

public nonisolated enum OrdnerEinordner {

    /// Kern des Dreiwegevergleichs für eine Kennung. `nil`, wenn das Objekt auf keiner
    /// Seite (mehr) existiert. Ein Stand ohne Eintrag für die Kennung wirkt wie kein Stand.
    /// - Parameter pfadGleich: Pfad in App und Ordner gleich (sonst „umbenennen“ statt „unverändert“).
    public static func entscheide(app a: OrdnerSignaturPaar?, ordner o: OrdnerSignaturPaar?, stand s: OrdnerSignaturPaar?,
                                  pfadGleich: Bool = true) -> OrdnerEinordnung? {
        let gleich: OrdnerEinordnung = pfadGleich ? .unveraendert : .hinaus(.umbenennen)
        guard let a else {
            guard let o else { return nil }
            if let s { return .inAppGeloescht(ordnerGeaendert: o.lesbar != s.lesbar) }
            return .herein(.neu)
        }
        guard let o else {
            if let s { return .aussenGeloescht(appGeaendert: a.alles != s.alles) }
            return .hinaus(.neu)
        }
        guard let s else {
            if a.alles == o.alles { return gleich }
            if a.lesbar == o.lesbar { return .nichtUebernommen }
            return .konflikt
        }
        let appWeicht = a.alles != s.alles
        let ordnerWeicht = o.lesbar != s.lesbar
        switch (appWeicht, ordnerWeicht) {
        case (false, false):
            if o.alles != s.alles { return .nichtUebernommen }
            return gleich
        case (true, false):
            return .hinaus(.geaendert)
        case (false, true):
            return .herein(.geaendert)
        case (true, true):
            if a.alles == o.alles { return gleich }
            if a.lesbar == o.lesbar { return .hinaus(.geaendert) }
            return .konflikt
        }
    }

    /// Ordnet jede Kennung aus App, Ordner und abgelehnten Dateien ein.
    static func ordne<D: OrdnerAbgleichDomaene>(app: OrdnerLeseErgebnis<D.Dokument>, ordner: OrdnerLeseErgebnis<D.Dokument>,
                                                stand: OrdnerAbgleichStand?, domaene: D) -> [OrdnerPlanZeile] {
        // Abgelehntes: nie „gelöscht“, nie hinausgeschrieben.
        var abgelehnt: [OrdnerKennung: (art: OrdnerArt?, pfad: String, gruende: [String])] = [:]
        for eintrag in ordner.abgelehnt {
            for kennung in kennungen(von: eintrag, app: app, stand: stand) {
                abgelehnt[kennung, default: (eintrag.art, eintrag.pfad, [])].gruende.append(eintrag.grund)
            }
        }
        for eintrag in app.abgelehnt {
            guard let kennung = eintrag.kennung else { continue }
            abgelehnt[kennung, default: (eintrag.art, eintrag.pfad, [])].gruende.append("Im Bestand: " + eintrag.grund)
        }

        var alle = Set(app.objekte.keys).union(ordner.objekte.keys)
        alle.formUnion(abgelehnt.keys)
        let titel = titelNachKennung(app: app, ordner: ordner)

        var zeilen: [OrdnerPlanZeile] = []
        for kennung in alle {
            let a = app.objekte[kennung]
            let o = ordner.objekte[kennung]
            let s = stand?[kennung]
            var zeile = OrdnerPlanZeile(
                kennung: kennung,
                art: o?.art ?? a?.art ?? abgelehnt[kennung]?.art ?? s?.art ?? .datei,
                titel: o?.titel ?? a?.titel ?? s?.pfad ?? abgelehnt[kennung]?.pfad ?? kennung.text,
                einordnung: .unveraendert,
                appPfad: a?.pfad,
                ordnerPfad: o?.pfad ?? abgelehnt[kennung]?.pfad,
                standPfad: s?.pfad,
                ohneKennung: o?.ohneKennung ?? false
            )
            if let eintrag = abgelehnt[kennung] {
                zeile.einordnung = .abgelehnt(grund: eintrag.gruende.joined(separator: " "))
                zeilen.append(zeile)
                continue
            }
            guard var einordnung = entscheide(
                app: a.map { OrdnerSignaturPaar($0) }, ordner: o.map { OrdnerSignaturPaar($0) },
                stand: s.map { OrdnerSignaturPaar($0) }, pfadGleich: a?.pfad == o?.pfad
            ) else { continue }

            switch einordnung {
            case .herein(let art):
                guard let o else { break }
                if art != .neu, let a { einordnung = .herein(hereinArt(app: a, ordner: o)) }
                zeile.differenz = domaene.differenz(alt: a, neu: o, titel: titel)
            case .konflikt:
                if let o { zeile.differenz = domaene.differenz(alt: a, neu: o, titel: titel) }
            case .inAppGeloescht:
                if let o { zeile.differenz = domaene.differenz(alt: nil, neu: o, titel: titel) }
            case .hinaus(.geaendert):
                if let o, let s { zeile.ueberschreibtAussen = o.signaturAlles != s.signaturAlles }
            default:
                break
            }
            zeile.einordnung = einordnung
            zeilen.append(zeile)
        }
        ergaenzeVerwendungen(&zeilen, app: app, domaene: domaene)
        return sortiert(zeilen, domaene: domaene)
    }

    static func sortiert<D: OrdnerAbgleichDomaene>(_ zeilen: [OrdnerPlanZeile], domaene: D) -> [OrdnerPlanZeile] {
        var rang: [OrdnerArt: Int] = [:]
        for art in Set(zeilen.map(\.art)) { rang[art] = domaene.darstellung(art).rang }
        return zeilen.sorted {
            let r0 = rang[$0.art] ?? 0, r1 = rang[$1.art] ?? 0
            if r0 != r1 { return r0 < r1 }
            if $0.art != $1.art { return $0.art.rawValue < $1.art.rawValue }
            if $0.titel != $1.titel { return $0.titel < $1.titel }
            return $0.kennung < $1.kennung
        }
    }

    /// Titel je Kennung für die Differenz: aus der App, sonst aus dem Ordner.
    static func titelNachKennung<D>(app: OrdnerLeseErgebnis<D>, ordner: OrdnerLeseErgebnis<D>) -> [OrdnerKennung: String] {
        var titel: [OrdnerKennung: String] = [:]
        for seite in [ordner, app] {
            for (kennung, objekt) in seite.objekte where !objekt.titel.isEmpty { titel[kennung] = objekt.titel }
        }
        return titel
    }

    private static func hereinArt<D>(app a: OrdnerObjekt<D>, ordner o: OrdnerObjekt<D>) -> OrdnerHereinArt {
        let verschoben = a.eltern != o.eltern
        let geaendert = a.signaturInhalt != o.signaturInhalt
        switch (verschoben, geaendert) {
        case (true, true): return .verschobenUndGeaendert
        case (true, false): return .verschoben
        default: return .geaendert
        }
    }

    /// Kennungen, für die eine abgelehnte Datei steht. Ist die Kennung nicht lesbar,
    /// über die Pfade: im Stand (Hauptdatei oder geschriebene Dateien, auch unterhalb
    /// eines abgelehnten Ordners) oder im Abbild der App.
    static func kennungen<D>(von eintrag: OrdnerAbgelehnt, app: OrdnerLeseErgebnis<D>,
                             stand: OrdnerAbgleichStand?) -> [OrdnerKennung] {
        if let kennung = eintrag.kennung { return [kennung] }
        let pfad = eintrag.pfad
        let praefix = pfad + "/"
        let ordner = eintrag.bereich.ordner.map { $0 + "/" }
        func passt(_ p: String) -> Bool {
            p == pfad || p.hasPrefix(praefix) || ordner.contains { p.hasPrefix($0) }
        }
        func trifft(_ hauptpfad: String, _ dateien: some Collection<String>) -> Bool {
            passt(hauptpfad) || dateien.contains(where: passt)
        }
        var treffer = Set<OrdnerKennung>()
        if let stand {
            for (text, standEintrag) in stand.objekte where trifft(standEintrag.pfad, standEintrag.dateien.keys) {
                treffer.insert(OrdnerKennung(text))
            }
        }
        for (kennung, objekt) in app.objekte where trifft(objekt.pfad, objekt.dateien.keys) {
            treffer.insert(kennung)
        }
        if treffer.isEmpty { return [.datei(pfad)] }
        return treffer.sorted()
    }

    /// Trägt an Zeilen „außen gelöscht“ die Verwendungen in der App und die Objekte
    /// ein, deren Elternobjekt es ist (Hinweis vor dem Löschen).
    static func ergaenzeVerwendungen<D: OrdnerAbgleichDomaene>(_ zeilen: inout [OrdnerPlanZeile],
                                                               app: OrdnerLeseErgebnis<D.Dokument>, domaene: D) {
        let geloescht = zeilen.indices.filter {
            if case .aussenGeloescht = zeilen[$0].einordnung { true } else { false }
        }
        guard !geloescht.isEmpty else { return }
        var zaehler: [OrdnerKennung: [OrdnerKennung: Int]] = [:]
        var inhalte: [OrdnerKennung: [OrdnerKennung]] = [:]
        for (kennung, objekt) in app.objekte {
            for verweis in domaene.verweise(objekt) { zaehler[verweis.ziel, default: [:]][kennung, default: 0] += 1 }
            if let eltern = objekt.eltern { inhalte[eltern, default: []].append(kennung) }
        }
        for i in geloescht {
            let ziel = zeilen[i].kennung
            zeilen[i].verwendetIn = (zaehler[ziel] ?? [:]).map { verwender, anzahl in
                OrdnerVerwendung(objekt: verwender, art: app.objekte[verwender]?.art ?? .datei, anzahl: anzahl)
            }.sorted { $0.objekt < $1.objekt }
            zeilen[i].inhalte = (inhalte[ziel] ?? []).sorted()
        }
    }
}

// MARK: - Lesen mit Prüfungen des Kits

nonisolated enum OrdnerLeser {

    /// Liest über den Leser der App, lehnt doppelte Kennungen ab und setzt die Signaturen.
    static func lies<D: OrdnerAbgleichDomaene>(_ dateien: [String: OrdnerDateiInhalt], seite: OrdnerSeite,
                                               domaene: D) throws -> OrdnerLeseErgebnis<D.Dokument> {
        let lesung = try domaene.lies(dateien, seite: seite)
        var ergebnis = OrdnerLeseErgebnis<D.Dokument>()
        ergebnis.abgelehnt = lesung.abgelehnt
        ergebnis.nichtZugeordnet = lesung.nichtZugeordnet.sorted()

        // Eine Kennung darf im ganzen Dateibestand nur einmal vorkommen — als Objekt
        // oder als Baustein. Sonst träfe das Einlesen mehrere Objekte; betroffen sind
        // alle Träger, keiner wird bevorzugt.
        let kandidaten = lesung.objekte
        var vorkommen: [OrdnerKennung: [Int]] = [:]
        var gruende: [Int: [String]] = [:]
        for (index, kandidat) in kandidaten.enumerated() {
            var eigene = Set<OrdnerKennung>()
            for kennung in [kandidat.kennung] + domaene.innereKennungen(kandidat) {
                guard eigene.insert(kennung).inserted else {
                    gruende[index, default: []].append("Kennung \(kennung.text) kommt in dieser Datei mehrfach vor.")
                    continue
                }
                vorkommen[kennung, default: []].append(index)
            }
        }
        for (kennung, liste) in vorkommen where liste.count > 1 {
            let pfade = liste.map { kandidaten[$0].pfad }.sorted().joined(separator: ", ")
            for index in liste {
                gruende[index, default: []].append("Kennung \(kennung.text) kommt mehrfach vor (\(pfade)).")
            }
        }
        for (index, kandidat) in kandidaten.enumerated() {
            if let liste = gruende[index] {
                ergebnis.abgelehnt.append(OrdnerAbgelehnt(
                    pfad: kandidat.pfad, grund: liste.sorted().joined(separator: " "), kennung: kandidat.kennung,
                    art: kandidat.art, bereich: OrdnerDateibereich(pfade: Set(kandidat.dateien.keys).union([kandidat.pfad]))))
            } else {
                var objekt = kandidat
                OrdnerSignatur.versehe(&objekt, domaene: domaene)
                ergebnis.objekte[objekt.kennung] = objekt
            }
        }
        ergebnis.abgelehnt.sort { $0.pfad != $1.pfad ? $0.pfad < $1.pfad : $0.grund < $1.grund }
        return ergebnis
    }
}

// MARK: - Verweisprüfung

nonisolated enum OrdnerVerweisPruefung {

    /// Prüft die Ordner-Objekte gegen Ordner und App und verschiebt Beanstandetes nach
    /// `abgelehnt`: Verweis ins Leere, falsche Art, unbekanntes Elternobjekt, Wechsel der
    /// Art, Ring über „enthält“. Läuft bis zum Fixpunkt: Verweist ein neues Objekt auf
    /// ein anderes neues, das abgelehnt wurde, fällt es mit.
    /// - Parameters:
    ///   - nichtGewaehlt: Objekte des Ordners, die beim Anwenden nicht ausgewählt
    ///     sind. Ein Verweis darauf gilt als unbekannt; die Meldung nennt den Grund.
    ///   - vorab: Ablehnungen der Vorprüfung der App (R13), Kennung → Grund; sie fallen
    ///     zuerst, was an ihnen hängt, im Fixpunkt mit.
    static func pruefe<D: OrdnerAbgleichDomaene>(_ ordner: OrdnerLeseErgebnis<D.Dokument>,
                                                 gegen app: OrdnerLeseErgebnis<D.Dokument>, domaene: D,
                                                 nichtGewaehlt: [OrdnerKennung: OrdnerObjekt<D.Dokument>] = [:],
                                                 vorab: [OrdnerKennung: String] = [:])
        -> OrdnerLeseErgebnis<D.Dokument> {
        var ergebnis = ordner
        var bestandArt: [OrdnerKennung: OrdnerArt] = [:]
        for (kennung, objekt) in app.objekte { bestandArt[kennung] = objekt.art }
        for abgelehnt in app.abgelehnt {
            if let kennung = abgelehnt.kennung, let art = abgelehnt.art, bestandArt[kennung] == nil {
                bestandArt[kennung] = art
            }
        }
        func bezeichnung(_ art: OrdnerArt) -> String { domaene.darstellung(art).bezeichnung }

        // Ein Objekt kann seine Art nicht wechseln.
        var gruende: [OrdnerKennung: String] = [:]
        for (kennung, objekt) in ergebnis.objekte {
            if let art = bestandArt[kennung], art != objekt.art {
                gruende[kennung] = "Die Kennung gehört in der App zu einem Objekt der Art \(bezeichnung(art))."
            }
        }
        gruende.merge(vorab) { eigener, _ in eigener }
        lehneAb(gruende, in: &ergebnis)

        while true {
            var bekannt = bestandArt
            for (kennung, objekt) in ergebnis.objekte { bekannt[kennung] = objekt.art }
            var neu: [OrdnerKennung: String] = [:]
            for (kennung, objekt) in ergebnis.objekte {
                var meldungen: [String] = []
                func unbekannt(_ ziel: OrdnerKennung, stelle: String) {
                    if let objekt = nichtGewaehlt[ziel] {
                        meldungen.append("\(stelle): \(bezeichnung(objekt.art)) „\(objekt.titel)“ ist neu im Ordner, aber nicht zur Übernahme ausgewählt.")
                    } else {
                        meldungen.append("\(stelle): Die Kennung \(ziel.text) gibt es weder im Ordner noch in der App.")
                    }
                }
                if let eltern = objekt.eltern, bekannt[eltern] == nil {
                    unbekannt(eltern, stelle: "Lage")
                }
                for verweis in domaene.verweise(objekt) {
                    guard let art = bekannt[verweis.ziel] else {
                        unbekannt(verweis.ziel, stelle: verweis.stelle)
                        continue
                    }
                    if !verweis.arten.isEmpty, !verweis.arten.contains(art) {
                        let erwartet = verweis.arten.map(bezeichnung).sorted().joined(separator: " oder ")
                        meldungen.append("\(verweis.stelle): \(verweis.ziel.text) ist \(bezeichnung(art)), erwartet \(erwartet).")
                    }
                }
                if !meldungen.isEmpty { neu[kennung] = meldungen.joined(separator: " ") }
            }
            if neu.isEmpty { neu = ringe(ergebnis.objekte, app: app.objekte, domaene: domaene) }
            if neu.isEmpty { break }
            lehneAb(neu, in: &ergebnis)
        }
        ergebnis.abgelehnt.sort { $0.pfad != $1.pfad ? $0.pfad < $1.pfad : $0.grund < $1.grund }
        return ergebnis
    }

    private static func lehneAb<X>(_ gruende: [OrdnerKennung: String], in ergebnis: inout OrdnerLeseErgebnis<X>) {
        for (kennung, grund) in gruende {
            guard let objekt = ergebnis.objekte.removeValue(forKey: kennung) else { continue }
            ergebnis.abgelehnt.append(OrdnerAbgelehnt(
                pfad: objekt.pfad, grund: grund, kennung: kennung, art: objekt.art,
                bereich: OrdnerDateibereich(pfade: Set(objekt.dateien.keys).union([objekt.pfad]))))
        }
    }

    /// Objekte, die sich über Ordner und App selbst enthalten. Für ein Objekt gilt die
    /// Fassung im Ordner, sonst die der App.
    static func ringe<D: OrdnerAbgleichDomaene>(_ ordner: [OrdnerKennung: OrdnerObjekt<D.Dokument>],
                                                app: [OrdnerKennung: OrdnerObjekt<D.Dokument>],
                                                domaene: D) -> [OrdnerKennung: String] {
        func kinder(_ kennung: OrdnerKennung) -> [OrdnerKennung] {
            guard let objekt = ordner[kennung] ?? app[kennung] else { return [] }
            return domaene.verweise(objekt).filter(\.enthaelt).map(\.ziel)
        }
        var ergebnis: [OrdnerKennung: String] = [:]
        for (start, objekt) in ordner {
            var besucht = Set<OrdnerKennung>()
            var stapel = kinder(start)
            while let kennung = stapel.popLast() {
                if kennung == start {
                    ergebnis[start] = "\(domaene.darstellung(objekt.art).bezeichnung) „\(objekt.titel)“ enthält sich selbst (direkt oder über andere)."
                    break
                }
                guard besucht.insert(kennung).inserted else { continue }
                stapel.append(contentsOf: kinder(kennung))
            }
        }
        return ergebnis
    }
}

// MARK: - Rechnung

/// Plan samt der gelesenen Seiten — was das Anwenden braucht, die Vorschau aber nicht
/// halten soll.
nonisolated struct OrdnerRechnung<Dokument: Sendable>: Sendable {
    var abbild: OrdnerAbbild
    var app: OrdnerLeseErgebnis<Dokument>
    var ordner: OrdnerLeseErgebnis<Dokument>
    /// Der Ordner als Dateibestand (ohne Übergangenes), wie gelesen.
    var ordnerDateien: [String: OrdnerDateiInhalt]
    var stand: OrdnerAbgleichStand?
    var plan: OrdnerAbgleichPlan
    /// Zeitpunkt des wegen eines leeren Ordners verworfenen Stands; dann ist `stand` `nil`.
    var standVerworfen: Date?
}

nonisolated enum OrdnerRechner {

    /// Manifest prüfen, beide Seiten lesen, Verweise prüfen, einordnen.
    static func rechne<D: OrdnerAbgleichDomaene>(domaene: D, abbild: OrdnerAbbild,
                                                 ordnerDateien: [String: OrdnerDateiInhalt],
                                                 stand: OrdnerAbgleichStand?) throws -> OrdnerRechnung<D.Dokument> {
        let konfiguration = domaene.konfiguration
        var hinweise = try OrdnerManifest.pruefe(ordnerDateien, konfiguration: konfiguration)
        let app = try OrdnerLeser.lies(OrdnerManifest.ohne(abbild.dateien, konfiguration), seite: .app, domaene: domaene)
        let gelesen = try OrdnerLeser.lies(OrdnerManifest.ohne(ordnerDateien, konfiguration), seite: .ordner, domaene: domaene)
        let ordner = OrdnerVerweisPruefung.pruefe(gelesen, gegen: app, domaene: domaene)
        let zeilen = OrdnerEinordner.ordne(app: app, ordner: ordner, stand: stand, domaene: domaene)
        var arten: [OrdnerArt: OrdnerArtDarstellung] = [:]
        for art in Set(zeilen.map(\.art)) { arten[art] = domaene.darstellung(art) }
        hinweise += abbild.hinweise
        let plan = OrdnerAbgleichPlan(zeilen: zeilen, nichtZugeordnet: ordner.nichtZugeordnet, hinweise: hinweise, arten: arten)
        return OrdnerRechnung(abbild: abbild, app: app, ordner: ordner, ordnerDateien: ordnerDateien, stand: stand, plan: plan)
    }
}

// MARK: - Manifest

nonisolated enum OrdnerManifest {

    /// Inhalt der Manifestdatei.
    static func inhalt(_ konfiguration: OrdnerAbgleichKonfiguration) -> OrdnerDateiInhalt {
        var text = "formatVersion: \(konfiguration.formatVersion)\n"
        // Zusatzfelder einzeln kodiert: deterministische Reihenfolge, YAML-sicher.
        for (schluessel, wert) in konfiguration.manifestZusatz.sorted(by: { $0.key < $1.key })
        where schluessel != "formatVersion" {
            if let zeile = try? OrdnerYAML.kodiere([schluessel: wert]), let zeile = String(data: zeile, encoding: .utf8) {
                text += zeile.hasSuffix("\n") ? zeile : zeile + "\n"
            }
        }
        return OrdnerDateiInhalt(text: text)
    }

    /// Der Dateibestand ohne Manifest (der Leser der App sieht es nicht).
    static func ohne(_ dateien: [String: OrdnerDateiInhalt], _ konfiguration: OrdnerAbgleichKonfiguration)
        -> [String: OrdnerDateiInhalt] {
        guard let manifest = konfiguration.manifest else { return dateien }
        var rest = dateien
        rest.removeValue(forKey: manifest)
        return rest
    }

    /// Prüft das Manifest im Ordner. Eine neuere Formatversion bricht ab; ein
    /// unlesbares Manifest ist ein Hinweis (es wird neu geschrieben).
    static func pruefe(_ dateien: [String: OrdnerDateiInhalt], konfiguration: OrdnerAbgleichKonfiguration) throws -> [String] {
        guard let pfad = konfiguration.manifest, let inhalt = dateien[pfad] else { return [] }
        struct Kopf: Decodable { var formatVersion: Int }
        guard let daten = try? inhalt.daten(), let kopf = try? OrdnerYAML.dekodiere(Kopf.self, aus: daten) else {
            return ["„\(pfad)“ ist nicht lesbar und wird neu geschrieben."]
        }
        if kopf.formatVersion > konfiguration.formatVersion {
            throw OrdnerAbgleichFehler.formatVersionZuNeu(gefunden: kopf.formatVersion, unterstuetzt: konfiguration.formatVersion)
        }
        return []
    }
}
