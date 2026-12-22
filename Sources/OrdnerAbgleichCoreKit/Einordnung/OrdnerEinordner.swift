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
        // Abgelehntes: nie „gelöscht“, nie hinausgeschrieben. Folge-Ablehnung nur, wenn
        // keiner der Gründe ein eigener ist (Referenz R14).
        var abgelehnt: [OrdnerKennung: Ablehnung] = [:]
        for eintrag in ordner.abgelehnt {
            for kennung in kennungen(von: eintrag, app: app, stand: stand) {
                var a = abgelehnt[kennung] ?? Ablehnung(art: eintrag.art, pfad: eintrag.pfad)
                a.gruende.append(eintrag.grund)
                if eintrag.folgeVon.isEmpty { a.eigen = true } else { a.folgeVon.formUnion(eintrag.folgeVon) }
                abgelehnt[kennung] = a
            }
        }
        for eintrag in app.abgelehnt {
            guard let kennung = eintrag.kennung else { continue }
            var a = abgelehnt[kennung] ?? Ablehnung(art: eintrag.art, pfad: eintrag.pfad)
            a.gruende.append("Im Bestand: " + eintrag.grund)
            a.eigen = true
            abgelehnt[kennung] = a
        }

        var alle = Set(app.objekte.keys).union(ordner.objekte.keys)
        alle.formUnion(abgelehnt.keys)
        alle.formUnion(ordner.unveraendert.keys)
        let titel = titelNachKennung(app: app, ordner: ordner)

        var zeilen: [OrdnerPlanZeile] = []
        for kennung in alle {
            let a = app.objekte[kennung]
            let o = ordner.objekte[kennung]
            let s = stand?[kennung]
            // Abgelehnt, aber gegenüber dem Stand unverändert: Die Ordnerseite gilt als
            // gleich dem Stand — sie käme nicht herein und blockiert nichts (R14).
            let unveraendert = o == nil && abgelehnt[kennung] == nil ? ordner.unveraendert[kennung] : nil
            var zeile = OrdnerPlanZeile(
                kennung: kennung,
                art: o?.art ?? a?.art ?? abgelehnt[kennung]?.art ?? s?.art ?? .datei,
                titel: o?.titel ?? a?.titel ?? s?.pfad ?? abgelehnt[kennung]?.pfad ?? kennung.text,
                einordnung: .unveraendert,
                appPfad: a?.pfad,
                ordnerPfad: o?.pfad ?? abgelehnt[kennung]?.pfad ?? (unveraendert == nil ? nil : s?.pfad ?? unveraendert?.pfad),
                standPfad: s?.pfad,
                ohneKennung: o?.ohneKennung ?? false
            )
            if let eintrag = abgelehnt[kennung] {
                zeile.einordnung = .abgelehnt(grund: eintrag.gruende.joined(separator: " "))
                zeile.folgeVon = eintrag.eigen ? [] : eintrag.folgeVon.sorted()
                zeilen.append(zeile)
                continue
            }
            let ordnerPaar: OrdnerSignaturPaar? = o.map { OrdnerSignaturPaar($0) }
                ?? (unveraendert != nil ? s.map { OrdnerSignaturPaar($0) } : nil)
            guard var einordnung = entscheide(
                app: a.map { OrdnerSignaturPaar($0) }, ordner: ordnerPaar,
                stand: s.map { OrdnerSignaturPaar($0) }, pfadGleich: a?.pfad == (o?.pfad ?? zeile.ordnerPfad)
            ) else { continue }
            if let unveraendert {
                // Ohne lesbare Ordnerfassung gibt es nichts wieder einzulesen.
                if case .inAppGeloescht = einordnung { zeile.sperrGrund = unveraendert.grund }
                // Außen fehlende Dateien, die die App noch hat, schreibt sie wieder hinaus (R14).
                if let a, !unveraendert.fehlend.isEmpty {
                    let s = OrdnerNamen.vergleichsschluessel
                    let vorhanden = Set(a.dateien.keys.map(s))
                    zeile.wiederherzustellen = unveraendert.fehlend.filter { vorhanden.contains(s($0)) }.sorted()
                    if einordnung == .unveraendert, !zeile.wiederherzustellen.isEmpty {
                        einordnung = .hinaus(.wiederherstellen)
                    }
                }
                zeile.einordnung = einordnung
                zeilen.append(zeile)
                continue
            }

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
        ergaenzeAbhaengigkeiten(&zeilen, app: app, ordner: ordner, domaene: domaene)
        return sortiert(zeilen, domaene: domaene)
    }

    /// Trägt an Zeilen, die eingelesen werden können, die Objekte ein, ohne die sie beim
    /// Anwenden nicht übernommen werden können (R17): Lage und harte Verweise auf außen
    /// Gelöschtes, Lage und jeder Verweis auf Objekte, die es nur im Ordner gibt.
    static func ergaenzeAbhaengigkeiten<D: OrdnerAbgleichDomaene>(_ zeilen: inout [OrdnerPlanZeile],
                                                                  app: OrdnerLeseErgebnis<D.Dokument>,
                                                                  ordner: OrdnerLeseErgebnis<D.Dokument>, domaene: D) {
        var aussenGeloescht = Set<OrdnerKennung>()
        for zeile in zeilen {
            if case .aussenGeloescht = zeile.einordnung { aussenGeloescht.insert(zeile.kennung) }
        }
        for i in zeilen.indices {
            switch zeilen[i].einordnung {
            case .herein, .konflikt, .inAppGeloescht: break
            default: continue
            }
            let kennung = zeilen[i].kennung
            guard let objekt = ordner.objekte[kennung] else { continue }
            var ziele: [(ziel: OrdnerKennung, stelle: String, weich: Bool)] = []
            if let eltern = objekt.eltern { ziele.append((eltern, "Lage", false)) }
            for verweis in domaene.verweise(objekt) { ziele.append((verweis.ziel, verweis.stelle, verweis.weich)) }
            var abhaengig: [OrdnerAbhaengigkeit] = []
            var gesehen = Set<String>()
            for (ziel, stelle, weich) in ziele where ziel != kennung {
                let bedingung: OrdnerAbhaengigkeit.Bedingung
                if app.objekte[ziel] == nil, ordner.objekte[ziel] != nil {
                    bedingung = .wirdEingelesen
                } else if aussenGeloescht.contains(ziel), !weich {
                    bedingung = .wirdGeloescht
                } else {
                    continue
                }
                guard gesehen.insert(ziel.text + "|" + bedingung.rawValue).inserted else { continue }
                abhaengig.append(OrdnerAbhaengigkeit(ziel: ziel, stelle: stelle, bedingung: bedingung))
            }
            zeilen[i].haengtAn = abhaengig.sorted { ($0.ziel, $0.stelle) < ($1.ziel, $1.stelle) }
        }
    }

    /// Gesammelte Ablehnungen einer Kennung beim Einordnen.
    private struct Ablehnung {
        var art: OrdnerArt?
        var pfad: String
        var gruende: [String] = []
        var folgeVon: Set<OrdnerKennung> = []
        var eigen = false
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
                                               domaene: D, messung: OrdnerMessMelder? = nil) throws -> OrdnerLeseErgebnis<D.Dokument> {
        let name = seite == .app ? "app" : "ordner"
        let lesung = try OrdnerMessen.miss("lies.\(name)", messung) { try domaene.lies(dateien, seite: seite) }
        return OrdnerMessen.miss("signatur.\(name)", messung) { pruefeUndVersehe(lesung, domaene: domaene) }
    }

    private static func pruefeUndVersehe<D: OrdnerAbgleichDomaene>(_ lesung: OrdnerLesung<D.Dokument>,
                                                                   domaene: D) -> OrdnerLeseErgebnis<D.Dokument> {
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
                                                 vorab: [OrdnerKennung: OrdnerVorabGrund] = [:])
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

        // Ein Objekt kann seine Art nicht wechseln. Gründe der Vorprüfung kommen dazu —
        // alle eigenständigen Gründe stehen nebeneinander, keiner verdeckt den anderen.
        var gruende: [OrdnerKennung: Gruende] = [:]
        for (kennung, objekt) in ergebnis.objekte {
            if let art = bestandArt[kennung], art != objekt.art {
                gruende[kennung, default: Gruende()].eigene.append(
                    "Die Kennung gehört in der App zu einem Objekt der Art \(bezeichnung(art)).")
            }
        }
        for (kennung, grund) in vorab.sorted(by: { $0.key < $1.key }) where ergebnis.objekte[kennung] != nil {
            if grund.folgeVon.isEmpty {
                gruende[kennung, default: Gruende()].eigene.append(grund.grund)
            } else {
                gruende[kennung, default: Gruende()].folge.append(grund.grund)
                gruende[kennung, default: Gruende()].folgeVon.formUnion(grund.folgeVon)
            }
        }
        lehneAb(gruende, in: &ergebnis)

        while true {
            var bekannt = bestandArt
            for (kennung, objekt) in ergebnis.objekte { bekannt[kennung] = objekt.art }
            // Im Ordner abgelehnte Objekte, die die App nicht kennt: Was an ihnen hängt,
            // ist eine Folge-Ablehnung.
            var abgelehntImOrdner: [OrdnerKennung: String] = [:]
            for eintrag in ergebnis.abgelehnt {
                guard let kennung = eintrag.kennung, abgelehntImOrdner[kennung] == nil else { continue }
                if let objekt = ergebnis.abgelehnteObjekte[kennung] {
                    abgelehntImOrdner[kennung] = "\(bezeichnung(objekt.art)) „\(objekt.titel)“"
                } else {
                    let art = eintrag.art.map(bezeichnung) ?? "Objekt"
                    abgelehntImOrdner[kennung] = "\(art) \(kennung.text) (\(eintrag.pfad))"
                }
            }
            var neu: [OrdnerKennung: Gruende] = [:]
            for (kennung, objekt) in ergebnis.objekte {
                var g = Gruende()
                func unbekannt(_ ziel: OrdnerKennung, stelle: String) {
                    if let objekt = nichtGewaehlt[ziel] {
                        g.eigene.append("\(stelle): \(bezeichnung(objekt.art)) „\(objekt.titel)“ ist neu im Ordner, aber nicht zur Übernahme ausgewählt.")
                    } else if let beschreibung = abgelehntImOrdner[ziel] {
                        g.folge.append("\(stelle): hängt am abgelehnten Objekt \(beschreibung).")
                        g.folgeVon.insert(ziel)
                    } else {
                        g.eigene.append("\(stelle): verweist auf \(ziel.text), das es weder im Ordner noch in der App gibt.")
                    }
                }
                if let eltern = objekt.eltern, bekannt[eltern] == nil {
                    unbekannt(eltern, stelle: "Lage")
                }
                for verweis in domaene.verweise(objekt) {
                    guard let art = bekannt[verweis.ziel] else {
                        // Weich (R9): Ein Ziel, das es nicht (mehr) gibt, übernimmt die App
                        // selbst; nur ein abgelehntes oder nicht gewähltes neues hält auf.
                        if verweis.weich, nichtGewaehlt[verweis.ziel] == nil, abgelehntImOrdner[verweis.ziel] == nil {
                            continue
                        }
                        unbekannt(verweis.ziel, stelle: verweis.stelle)
                        continue
                    }
                    if !verweis.arten.isEmpty, !verweis.arten.contains(art) {
                        let erwartet = verweis.arten.map(bezeichnung).sorted().joined(separator: " oder ")
                        g.eigene.append("\(verweis.stelle): \(verweis.ziel.text) ist \(bezeichnung(art)), erwartet \(erwartet).")
                    }
                }
                if !g.istLeer { neu[kennung] = g }
            }
            if neu.isEmpty {
                neu = ringe(ergebnis.objekte, app: app.objekte, domaene: domaene).mapValues { Gruende(eigene: [$0]) }
            }
            if neu.isEmpty { break }
            lehneAb(neu, in: &ergebnis)
        }
        ergebnis.abgelehnt.sort { $0.pfad != $1.pfad ? $0.pfad < $1.pfad : $0.grund < $1.grund }
        return ergebnis
    }

    /// Gründe einer Ablehnung: eigene und solche, die nur an anderen Ablehnungen hängen.
    struct Gruende {
        var eigene: [String] = []
        var folge: [String] = []
        var folgeVon: Set<OrdnerKennung> = []
        var istLeer: Bool { eigene.isEmpty && folge.isEmpty }
    }

    private static func lehneAb<X>(_ gruende: [OrdnerKennung: Gruende], in ergebnis: inout OrdnerLeseErgebnis<X>) {
        for (kennung, g) in gruende {
            guard let objekt = ergebnis.objekte.removeValue(forKey: kennung) else { continue }
            ergebnis.abgelehnteObjekte[kennung] = objekt
            ergebnis.abgelehnt.append(OrdnerAbgelehnt(
                pfad: objekt.pfad, grund: (g.eigene + g.folge).joined(separator: " "), kennung: kennung, art: objekt.art,
                bereich: OrdnerDateibereich(pfade: Set(objekt.dateien.keys).union([objekt.pfad])),
                folgeVon: g.eigene.isEmpty ? g.folgeVon.sorted() : []))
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
                                                 stand: OrdnerAbgleichStand?,
                                                 messung: OrdnerMessMelder? = nil) throws -> OrdnerRechnung<D.Dokument> {
        let konfiguration = domaene.konfiguration
        var hinweise = try OrdnerManifest.pruefe(ordnerDateien, konfiguration: konfiguration)
        let app = try OrdnerLeser.lies(OrdnerManifest.ohne(abbild.dateien, konfiguration), seite: .app, domaene: domaene,
                                       messung: messung)
        let gelesen = try OrdnerLeser.lies(OrdnerManifest.ohne(ordnerDateien, konfiguration), seite: .ordner, domaene: domaene,
                                           messung: messung)
        var ordner = OrdnerMessen.miss("verweise", messung) { OrdnerVerweisPruefung.pruefe(gelesen, gegen: app, domaene: domaene) }
        OrdnerMessen.miss("unveraendert", messung) {
            OrdnerUnveraendertPruefung.trenne(&ordner, app: app, stand: stand, ordnerDateien: ordnerDateien)
        }
        let zeilen = OrdnerMessen.miss("einordnen", messung) {
            OrdnerEinordner.ordne(app: app, ordner: ordner, stand: stand, domaene: domaene)
        }
        var arten: [OrdnerArt: OrdnerArtDarstellung] = [:]
        for art in Set(zeilen.map(\.art)) { arten[art] = domaene.darstellung(art) }
        hinweise += abbild.hinweise
        let plan = OrdnerAbgleichPlan(zeilen: zeilen, nichtZugeordnet: nichtZugeordnet(ordner, app: app),
                                      hinweise: hinweise, arten: arten)
        return OrdnerRechnung(abbild: abbild, app: app, ordner: ordner, ordnerDateien: ordnerDateien, stand: stand, plan: plan)
    }

    /// Dateien ohne Objekt für die Anzeige — ohne die, die ein Objekt noch nennt
    /// (Referenzzählung wie R12: Ordner, Abgelehntes, Abbild der App). Für den Neubeginn
    /// zählt weiter die ungefilterte Liste des Lesers.
    static func nichtZugeordnet<D>(_ ordner: OrdnerLeseErgebnis<D>, app: OrdnerLeseErgebnis<D>) -> [String] {
        guard !ordner.nichtZugeordnet.isEmpty else { return [] }
        let s = OrdnerNamen.vergleichsschluessel
        var genannt = Set<String>()
        for objekt in Array(ordner.objekte.values) + Array(ordner.abgelehnteObjekte.values) + Array(app.objekte.values) {
            for pfad in objekt.dateien.keys { genannt.insert(s(pfad)) }
        }
        for eintrag in ordner.unveraendert.values {
            for pfad in eintrag.dateien.keys { genannt.insert(s(pfad)) }
        }
        let bereiche = (ordner.abgelehnt + ordner.unveraendertAbgelehnt + app.abgelehnt).map(\.bereich)
        return ordner.nichtZugeordnet.filter { pfad in
            !genannt.contains(s(pfad)) && !bereiche.contains { $0.enthaelt(pfad) }
        }
    }
}

// MARK: - Unveränderte abgelehnte Fassungen

/// Grundsatz (Referenz R14): Eine Ordnerfassung, die gegenüber dem Stand unverändert ist,
/// wird nicht eingelesen. Scheitert ihr Lesen oder ihre Verweisprüfung nur, weil sich
/// **anderes** geändert hat (z. B. ein Objekt, auf das sie verweist, wurde außen gelöscht),
/// darf sie weder als „abgelehnt“ gelten noch das Hinausschreiben der App-Fassung blockieren.
nonisolated enum OrdnerUnveraendertPruefung {

    /// Verschiebt Ablehnungen, deren Dateien genau dem Stand entsprechen, aus `abgelehnt`
    /// nach `unveraendert`. Ausgenommen: Kennungen mit einem lesbaren Objekt, mit einer
    /// Ablehnung im Abbild der App oder ohne Stand-Eintrag; eine Datei, die mehrere Objekte
    /// trägt, nur wenn alle unverändert sind.
    static func trenne<D>(_ ordner: inout OrdnerLeseErgebnis<D>, app: OrdnerLeseErgebnis<D>,
                          stand: OrdnerAbgleichStand?, ordnerDateien: [String: OrdnerDateiInhalt]) {
        guard let stand, !ordner.abgelehnt.isEmpty else { return }
        let s = OrdnerNamen.vergleichsschluessel
        var vorhanden: [String: (pfad: String, hash: String)] = [:]
        for (pfad, inhalt) in ordnerDateien { vorhanden[s(pfad)] = (pfad, inhalt.hash) }
        let appAbgelehnt = Set(app.abgelehnt.compactMap(\.kennung))

        var kennungenJeEintrag: [[OrdnerKennung]] = []
        var eintraegeJeKennung: [OrdnerKennung: [Int]] = [:]
        for (index, eintrag) in ordner.abgelehnt.enumerated() {
            let kennungen = OrdnerEinordner.kennungen(von: eintrag, app: app, stand: stand)
            kennungenJeEintrag.append(kennungen)
            for kennung in kennungen { eintraegeJeKennung[kennung, default: []].append(index) }
        }

        // Dateien der Ablehnungen einer Kennung — gleich dem Stand?
        var gleich: [OrdnerKennung: [String: String]] = [:]
        var fehlendJeKennung: [OrdnerKennung: [String]] = [:]
        for (kennung, indizes) in eintraegeJeKennung {
            guard ordner.objekte[kennung] == nil, !appAbgelehnt.contains(kennung),
                  let eintrag = stand[kennung] else { continue }
            var dateien: [String: String] = [:]
            for index in indizes {
                let abgelehnt = ordner.abgelehnt[index]
                for pfad in [abgelehnt.pfad] + Array(abgelehnt.bereich.pfade) {
                    if let datei = vorhanden[s(pfad)] { dateien[datei.pfad] = datei.hash }
                }
                for unter in abgelehnt.bereich.ordner {
                    let praefix = s(unter) + "/"
                    for (schluessel, datei) in vorhanden where schluessel.hasPrefix(praefix) {
                        dateien[datei.pfad] = datei.hash
                    }
                }
            }
            guard !dateien.isEmpty, !eintrag.dateien.isEmpty else { continue }
            var standNachSchluessel: [String: String] = [:]
            for (pfad, hash) in eintrag.dateien { standNachSchluessel[s(pfad)] = hash }
            let ordnerGleich = dateien.allSatisfy { standNachSchluessel[s($0.key)] == $0.value }
            // Jede Datei des Stands liegt unverändert im Ordner oder fehlt (dann schreibt die
            // App sie wieder hinaus) — nur die Hauptdatei muss da sein.
            let standGleich = eintrag.dateien.allSatisfy { pfad, hash in vorhanden[s(pfad)].map { $0.hash == hash } ?? true }
                && vorhanden[s(eintrag.pfad)] != nil
            if ordnerGleich, standGleich {
                gleich[kennung] = dateien
                let fehlend = eintrag.dateien.keys.filter { vorhanden[s($0)] == nil }.sorted()
                if !fehlend.isEmpty { fehlendJeKennung[kennung] = fehlend }
            }
        }
        guard !gleich.isEmpty else { return }

        // Fixpunkt: Eine Ablehnung wandert nur, wenn alle ihre Kennungen wandern, und eine
        // Kennung nur mit allen ihren Ablehnungen.
        var frei = Set(gleich.keys)
        var beweglich = Set<Int>()
        while true {
            beweglich = Set(kennungenJeEintrag.indices.filter { index in
                let kennungen = kennungenJeEintrag[index]
                return !kennungen.isEmpty && kennungen.allSatisfy(frei.contains)
            })
            let weiter = frei.filter { (eintraegeJeKennung[$0] ?? []).allSatisfy(beweglich.contains) }
            if weiter == frei { break }
            frei = weiter
        }
        var verschoben = Set<Int>()
        for kennung in frei.sorted() {
            guard let dateien = gleich[kennung] else { continue }
            let indizes = eintraegeJeKennung[kennung] ?? []
            let eintraege = indizes.map { ordner.abgelehnt[$0] }
            ordner.unveraendert[kennung] = OrdnerUnveraendertAbgelehnt(
                pfad: eintraege.first?.pfad ?? stand[kennung]?.pfad ?? kennung.text,
                grund: eintraege.map(\.grund).joined(separator: " "),
                dateien: dateien,
                fehlend: fehlendJeKennung[kennung] ?? [])
            verschoben.formUnion(indizes)
        }
        guard !verschoben.isEmpty else { return }
        ordner.unveraendertAbgelehnt += verschoben.sorted().map { ordner.abgelehnt[$0] }
        ordner.abgelehnt = ordner.abgelehnt.indices.filter { !verschoben.contains($0) }.map { ordner.abgelehnt[$0] }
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
