//
//  TestDomaene.swift
//  OrdnerAbgleichTestHilfen
//
//  Eine kleine Fachdomäne, an der das Kit geprüft wird — zugleich das Beispiel für
//  `docs/referenz/ordner-abgleich.md` („So dockt eine App an“).
//
//  Bestand: Mappen, Notizen (mit Text, Verweisen „siehe“ und Anhängen) und
//  Schlagworte. Ordner:
//
//      ordner.yaml                                  (Manifest, vom Kit)
//      schlagworte.yaml                             (alle Schlagworte in einer Datei, E6)
//      mappen/<Mappe>/mappe.yaml
//      mappen/<Mappe>/<Notiz>.notiz/notiz.yaml
//      mappen/<Mappe>/<Notiz>.notiz/anhaenge/<Datei>  (Binärdaten, träge)
//      ohne-mappe/<Notiz>.notiz/…
//      bilder/<hash>.bin                            (inhaltsadressiert, von mehreren Notizen
//                                                    geteilt; jede nennt sie in `bilder:`)
//
//  Lesbar (wird eingelesen): Titel, Text, Verweise, Anhänge, Lage (Mappe), Namen der
//  Schlagworte. Nur Lesehilfe: die Titel hinter den Verweisen („siehe“).
//

import Foundation
import Synchronization
import OrdnerAbgleichCoreKit

nonisolated enum TestArt {
    static let mappe: OrdnerArt = "mappe"
    static let notiz: OrdnerArt = "notiz"
    static let schlagwort: OrdnerArt = "schlagwort"
}

// MARK: - Bestand der „App“

nonisolated struct TestMappe: Equatable, Sendable {
    var titel: String
}

nonisolated struct TestNotiz: Equatable, Sendable {
    var titel: String
    var text: String
    var mappe: String?
    var siehe: [String] = []
    var anhaenge: [String: Data] = [:]
    /// Inhaltsadressierte Bilder unter `bilder/<hash>.bin`, die mehrere Notizen teilen können.
    var bilder: [Data] = []
}

/// Inhaltsadressierte Bilder der Testdomäne.
nonisolated enum TestBild {
    /// Dateiname aus dem Inhalt.
    static func name(_ daten: Data) -> String { String(OrdnerHash.hex(daten).prefix(16)) + ".bin" }
    /// Pfad im Ordner.
    static func pfad(_ daten: Data) -> String { "bilder/" + name(daten) }
}

nonisolated struct TestZustand: Equatable, Sendable {
    var mappen: [String: TestMappe] = [:]
    var notizen: [String: TestNotiz] = [:]
    var schlagworte: [String: String] = [:]
}

// MARK: - Dokument (dekodiert)

nonisolated struct TestSiehe: Equatable, Sendable, Codable {
    var kennung: String
    var titel: String?
}

nonisolated struct TestNotizDokument: Equatable, Sendable {
    var text: String
    var siehe: [TestSiehe]
    /// Name → Inhalt (träge: nur Hash und Lader).
    var anhaenge: [String: OrdnerDateiInhalt]
    /// Geteilte Bilder in der genannten Reihenfolge (träge).
    var bilder: [OrdnerDateiInhalt] = []
}

nonisolated enum TestDokument: Equatable, Sendable {
    case mappe
    case notiz(TestNotizDokument)
    case schlagwort(name: String)
}

// MARK: - Dateiformate

nonisolated struct MappeDatei: Codable {
    var kennung: String?
    var titel: String
}

nonisolated struct NotizDatei: Codable {
    var kennung: String?
    var titel: String
    var text: String
    var siehe: [TestSiehe]?
    /// Namen unter `bilder/`.
    var bilder: [String]?
}

nonisolated struct SchlagwortDatei: Codable {
    var kennung: String?
    var name: String
}

/// Zählt, wie oft träge Anhänge tatsächlich geladen wurden.
nonisolated final class LadeZaehler: Sendable {
    private let wert = Mutex(0)
    func zaehle() { wert.withLock { $0 += 1 } }
    var anzahl: Int { wert.withLock { $0 } }
}

nonisolated enum TestFehler: Error, LocalizedError {
    case absichtlich
    var errorDescription: String? { "Absichtlich gescheitert." }
}

// MARK: - Andockstelle

@MainActor
final class TestDomaene: OrdnerAbgleichDomaene {
    typealias Dokument = TestDokument

    var zustand: TestZustand
    var scheitertBeimEinlesen = false
    /// Wie eine App mit Folgewirkung: Wird eine Notiz gelöscht, entfernt die App die
    /// Verweise anderer Notizen auf sie (diese ändern sich in der App mit).
    var loeschenEntferntVerweise = false
    /// Wie eine App mit Cascade: Wird eine Mappe gelöscht, gehen ihre Notizen mit — auch
    /// solche, zu denen keine eigene Entscheidung vorliegt.
    var loeschenMitInhalt = false
    nonisolated let konfiguration: OrdnerAbgleichKonfiguration
    nonisolated let ladeZaehler = LadeZaehler()
    /// Wie ein Leser, der Verweise selbst auflöst (z. B. weil er ohne das Ziel den Inhalt
    /// nicht deuten kann): Eine Notiz, deren „siehe“ auf keine im selben Dateibestand
    /// lesbare Notiz zeigt, lehnt schon der Leser ab — nicht erst die Verweisprüfung des Kits.
    nonisolated let strengeVerweise: Bool
    /// „siehe“ als weicher Verweis (R9, K13): Fehlt das Ziel nach dem Anwenden, lässt
    /// `wendeAn` den Verweis fallen, statt dass das Kit die Notiz überspringt.
    nonisolated let weicheVerweise: Bool

    init(_ zustand: TestZustand = TestZustand(), konfiguration: OrdnerAbgleichKonfiguration = .init(grosseDateiAb: 64),
         strengeVerweise: Bool = false, weicheVerweise: Bool = false) {
        self.zustand = zustand
        self.konfiguration = konfiguration
        self.strengeVerweise = strengeVerweise
        self.weicheVerweise = weicheVerweise
    }

    nonisolated func darstellung(_ art: OrdnerArt) -> OrdnerArtDarstellung {
        switch art {
        case TestArt.mappe: OrdnerArtDarstellung(bezeichnung: "Mappe", mehrzahl: "Mappen", symbol: "folder", rang: 0)
        case TestArt.notiz: OrdnerArtDarstellung(bezeichnung: "Notiz", mehrzahl: "Notizen", symbol: "note.text", rang: 1)
        case TestArt.schlagwort: OrdnerArtDarstellung(bezeichnung: "Schlagwort", mehrzahl: "Schlagworte", symbol: "tag", rang: 2)
        case .datei: .datei
        default: .unbekannt(art)
        }
    }

    // MARK: Hinaus

    func abbild() async throws -> OrdnerAbbild {
        var dateien: [String: OrdnerDateiInhalt] = [:]
        var mappenVergabe = OrdnerNamenVergabe()
        var mappenOrdner: [String: String] = [:]
        for (kennung, mappe) in zustand.mappen.sorted(by: { $0.key < $1.key }) {
            let ordner = "mappen/" + mappenVergabe.vergib(titel: mappe.titel, kennung: kennung)
            mappenOrdner[kennung] = ordner
            dateien[ordner + "/mappe.yaml"] = OrdnerDateiInhalt(try OrdnerYAML.kodiere(MappeDatei(kennung: kennung, titel: mappe.titel)))
        }
        var vergabe: [String: OrdnerNamenVergabe] = [:]
        let zaehler = ladeZaehler
        for (kennung, notiz) in zustand.notizen.sorted(by: { $0.key < $1.key }) {
            let eltern = notiz.mappe.flatMap { mappenOrdner[$0] } ?? "ohne-mappe"
            var namen = vergabe[eltern] ?? OrdnerNamenVergabe(reserviert: ["mappe.yaml"])
            let basis = eltern + "/" + namen.vergib(titel: notiz.titel, kennung: kennung, endung: ".notiz")
            vergabe[eltern] = namen
            let siehe = notiz.siehe.map { TestSiehe(kennung: $0, titel: zustand.notizen[$0]?.titel) }
            let bilder = notiz.bilder.map(TestBild.name)
            let datei = NotizDatei(kennung: kennung, titel: notiz.titel, text: notiz.text, siehe: siehe.isEmpty ? nil : siehe,
                                   bilder: bilder.isEmpty ? nil : bilder)
            dateien[basis + "/notiz.yaml"] = OrdnerDateiInhalt(try OrdnerYAML.kodiere(datei))
            for daten in notiz.bilder {
                // Geteilt: Jede Notiz nennt die Datei; der Inhalt ist derselbe.
                dateien[TestBild.pfad(daten)] = OrdnerDateiInhalt(hash: OrdnerHash.hex(daten), groesse: daten.count) {
                    zaehler.zaehle()
                    return daten
                }
            }
            for (name, daten) in notiz.anhaenge {
                // Träge: Hash jetzt, Bytes erst, wenn das Kit sie schreibt.
                dateien[basis + "/anhaenge/" + name] = OrdnerDateiInhalt(hash: OrdnerHash.hex(daten), groesse: daten.count) {
                    zaehler.zaehle()
                    return daten
                }
            }
        }
        if !zustand.schlagworte.isEmpty {
            let liste = zustand.schlagworte.sorted { $0.key < $1.key }.map { SchlagwortDatei(kennung: $0.key, name: $0.value) }
            dateien["schlagworte.yaml"] = OrdnerDateiInhalt(try OrdnerYAML.kodiere(liste))
        }
        return OrdnerAbbild(dateien: dateien)
    }

    // MARK: Lesen

    nonisolated func lies(_ dateien: [String: OrdnerDateiInhalt], seite: OrdnerSeite) throws -> OrdnerLesung<TestDokument> {
        var lesung = OrdnerLesung<TestDokument>()
        var verbraucht = Set<String>()

        func nachsicht(_ inhalt: OrdnerDateiInhalt) -> OrdnerKennung? {
            (try? inhalt.daten()).flatMap { OrdnerYAML.kennungNachsicht($0, kennungsFeld: "kennung") }.map(OrdnerKennung.init)
        }

        // Mappen
        var mappeNachOrdner: [String: OrdnerKennung] = [:]
        for (pfad, inhalt) in dateien.sorted(by: { $0.key < $1.key })
        where pfad.hasPrefix("mappen/") && pfad.hasSuffix("/mappe.yaml") && OrdnerPfad.tiefe(pfad) == 3 {
            verbraucht.insert(pfad)
            do {
                let datei = try OrdnerYAML.dekodiere(MappeDatei.self, aus: try inhalt.daten())
                let kennung = datei.kennung.map(OrdnerKennung.init) ?? .vorlaeufig(fuer: pfad)
                mappeNachOrdner[OrdnerPfad.ordner(von: pfad)] = kennung
                lesung.objekte.append(OrdnerObjekt(kennung: kennung, art: TestArt.mappe, titel: datei.titel, pfad: pfad,
                                                   dokument: .mappe, dateien: [pfad: inhalt], ohneKennung: datei.kennung == nil))
            } catch {
                lesung.abgelehnt.append(OrdnerAbgelehnt(pfad: pfad, grund: error.localizedDescription,
                                                        kennung: nachsicht(inhalt), art: TestArt.mappe))
            }
        }

        // Notizen
        var wurzeln = Set<String>()
        for pfad in dateien.keys {
            let teile = pfad.split(separator: "/")
            if let i = teile.firstIndex(where: { $0.hasSuffix(".notiz") }), i < teile.count - 1 {
                wurzeln.insert(teile[...i].joined(separator: "/"))
            }
        }
        notizen: for wurzel in wurzeln.sorted() {
            let teile = dateien.filter { $0.key.hasPrefix(wurzel + "/") }
            verbraucht.formUnion(teile.keys)
            let bereich = OrdnerDateibereich(pfade: Set(teile.keys), ordner: [wurzel])
            let yamlPfad = wurzel + "/notiz.yaml"
            guard let inhalt = dateien[yamlPfad] else {
                lesung.abgelehnt.append(OrdnerAbgelehnt(pfad: wurzel, grund: "notiz.yaml fehlt.", art: TestArt.notiz, bereich: bereich))
                continue
            }
            let datei: NotizDatei
            do {
                datei = try OrdnerYAML.dekodiere(NotizDatei.self, aus: try inhalt.daten())
            } catch {
                lesung.abgelehnt.append(OrdnerAbgelehnt(pfad: yamlPfad, grund: error.localizedDescription,
                                                        kennung: nachsicht(inhalt), art: TestArt.notiz, bereich: bereich))
                continue
            }
            let kennung = datei.kennung.map(OrdnerKennung.init) ?? .vorlaeufig(fuer: yamlPfad)
            let elternOrdner = OrdnerPfad.ordner(von: wurzel)
            var eltern: OrdnerKennung?
            if elternOrdner != "ohne-mappe" {
                guard let mappe = mappeNachOrdner[elternOrdner] else {
                    lesung.abgelehnt.append(OrdnerAbgelehnt(pfad: yamlPfad, grund: "Die Notiz liegt in keiner Mappe.",
                                                            kennung: kennung, art: TestArt.notiz, bereich: bereich))
                    continue
                }
                eltern = mappe
            }
            var anhaenge: [String: OrdnerDateiInhalt] = [:]
            var eigene: [String: OrdnerDateiInhalt] = [yamlPfad: inhalt]
            var bilder: [OrdnerDateiInhalt] = []
            for name in datei.bilder ?? [] {
                let pfad = "bilder/" + name
                guard let bild = dateien[pfad] else {
                    lesung.abgelehnt.append(OrdnerAbgelehnt(pfad: yamlPfad, grund: "Das Bild „\(name)“ fehlt.",
                                                            kennung: kennung, art: TestArt.notiz, bereich: bereich))
                    continue notizen
                }
                verbraucht.insert(pfad)
                bilder.append(bild)
                eigene[pfad] = bild
            }
            for (pfad, anhang) in teile where pfad != yamlPfad {
                if pfad.hasPrefix(wurzel + "/anhaenge/") {
                    anhaenge[String(pfad.dropFirst(wurzel.count + "/anhaenge/".count))] = anhang
                    eigene[pfad] = anhang
                } else {
                    lesung.nichtZugeordnet.append(pfad)
                }
            }
            lesung.objekte.append(OrdnerObjekt(
                kennung: kennung, art: TestArt.notiz, titel: datei.titel, pfad: yamlPfad, eltern: eltern,
                dokument: .notiz(TestNotizDokument(text: datei.text, siehe: datei.siehe ?? [], anhaenge: anhaenge, bilder: bilder)),
                dateien: eigene, ohneKennung: datei.kennung == nil))
        }

        if strengeVerweise {
            let lesbar = Set(lesung.objekte.filter { $0.art == TestArt.notiz }.map(\.kennung))
            var behalten: [OrdnerObjekt<TestDokument>] = []
            for objekt in lesung.objekte {
                guard case .notiz(let notiz) = objekt.dokument,
                      let fehlt = notiz.siehe.first(where: { !lesbar.contains(OrdnerKennung($0.kennung)) }) else {
                    behalten.append(objekt)
                    continue
                }
                lesung.abgelehnt.append(OrdnerAbgelehnt(
                    pfad: objekt.pfad, grund: "siehe: Notiz \(fehlt.kennung) ist im Ordner nicht lesbar.",
                    kennung: objekt.kennung, art: TestArt.notiz,
                    bereich: OrdnerDateibereich(pfade: Set(objekt.dateien.keys))))
            }
            lesung.objekte = behalten
        }

        // Schlagworte: mehrere Objekte in einer Datei.
        if let inhalt = dateien["schlagworte.yaml"] {
            verbraucht.insert("schlagworte.yaml")
            do {
                let liste = try OrdnerYAML.dekodiere([SchlagwortDatei].self, aus: try inhalt.daten())
                for eintrag in liste {
                    let kennung = eintrag.kennung.map(OrdnerKennung.init) ?? .vorlaeufig(fuer: "schlagworte.yaml#" + eintrag.name)
                    lesung.objekte.append(OrdnerObjekt(kennung: kennung, art: TestArt.schlagwort, titel: eintrag.name,
                                                       pfad: "schlagworte.yaml", dokument: .schlagwort(name: eintrag.name),
                                                       dateien: ["schlagworte.yaml": inhalt], ohneKennung: eintrag.kennung == nil))
                }
            } catch {
                lesung.abgelehnt.append(OrdnerAbgelehnt(pfad: "schlagworte.yaml", grund: error.localizedDescription))
            }
        }

        lesung.nichtZugeordnet += dateien.keys.filter { !verbraucht.contains($0) }
        return lesung
    }

    nonisolated func kanon(_ objekt: OrdnerObjekt<TestDokument>, umfang: OrdnerKanonUmfang) -> OrdnerKanon {
        switch objekt.dokument {
        case .mappe:
            return .objekt(["titel": .text(objekt.titel)])
        case .schlagwort(let name):
            return .objekt(["name": .text(name)])
        case .notiz(let notiz):
            var felder: [String: OrdnerKanon] = [
                "titel": .text(objekt.titel),
                "text": .text(notiz.text),
                "siehe": .menge(notiz.siehe.map { .text($0.kennung) }),
                "anhaenge": .objekt(notiz.anhaenge.mapValues { .inhalt($0) }),
            ]
            if !notiz.bilder.isEmpty { felder["bilder"] = .liste(notiz.bilder.map { .inhalt($0) }) }
            if umfang == .alles {
                // Lesehilfe: Titel hinter den Verweisen — schreibt die App, liest sie nicht.
                var titel: [String: OrdnerKanon] = [:]
                for verweis in notiz.siehe { titel[verweis.kennung] = .optional(verweis.titel) }
                felder["sieheTitel"] = .objekt(titel)
            }
            return .objekt(felder)
        }
    }

    nonisolated func verweise(_ objekt: OrdnerObjekt<TestDokument>) -> [OrdnerVerweisAngabe] {
        guard case .notiz(let notiz) = objekt.dokument else { return [] }
        return notiz.siehe.map {
            OrdnerVerweisAngabe(ziel: OrdnerKennung($0.kennung), arten: [TestArt.notiz], stelle: "siehe", weich: weicheVerweise)
        }
    }

    // MARK: Herein

    func wendeAn(_ auftrag: OrdnerEinleseAuftrag<TestDokument>) async throws -> OrdnerEinleseBericht {
        if scheitertBeimEinlesen { throw TestFehler.absichtlich }
        var neu = zustand
        var bericht = OrdnerEinleseBericht()
        func inApp(_ kennung: OrdnerKennung) -> String { (bericht.vergebeneKennungen[kennung] ?? kennung).text }

        for zeile in auftrag.einlesen {
            let objekt = zeile.ordner
            if objekt.ohneKennung {
                bericht.vergebeneKennungen[objekt.kennung] = OrdnerKennung(UUID())
            }
            let kennung = inApp(objekt.kennung)
            switch objekt.dokument {
            case .mappe:
                neu.mappen[kennung] = TestMappe(titel: objekt.titel)
            case .schlagwort(let name):
                neu.schlagworte[kennung] = name
            case .notiz(let notiz):
                var anhaenge: [String: Data] = [:]
                for (name, inhalt) in notiz.anhaenge { anhaenge[name] = try inhalt.daten() }
                neu.notizen[kennung] = TestNotiz(titel: objekt.titel, text: notiz.text, mappe: objekt.eltern.map(inApp),
                                                 siehe: notiz.siehe.map { inApp(OrdnerKennung($0.kennung)) }, anhaenge: anhaenge,
                                                 bilder: try notiz.bilder.map { try $0.daten() })
            }
        }
        for zeile in auftrag.loeschen {
            let kennung = zeile.app.kennung.text
            neu.mappen.removeValue(forKey: kennung)
            neu.notizen.removeValue(forKey: kennung)
            neu.schlagworte.removeValue(forKey: kennung)
            bericht.geloescht.insert(zeile.app.kennung)
            var weg: Set<String> = [kennung]
            if loeschenMitInhalt {
                for (andere, notiz) in neu.notizen where notiz.mappe == kennung {
                    neu.notizen.removeValue(forKey: andere)
                    weg.insert(andere)
                }
            }
            if loeschenEntferntVerweise {
                for (andere, notiz) in neu.notizen where notiz.siehe.contains(where: weg.contains) {
                    neu.notizen[andere]?.siehe.removeAll { weg.contains($0) }
                }
            }
        }
        // Weiche Verweise: Was danach fehlt, fällt weg (die Domäne geht selbst damit um).
        if weicheVerweise {
            let vorhanden = Set(neu.notizen.keys)
            for (kennung, notiz) in neu.notizen where notiz.siehe.contains(where: { !vorhanden.contains($0) }) {
                neu.notizen[kennung]?.siehe.removeAll { !vorhanden.contains($0) }
            }
        }
        // Alles oder nichts: erst am Ende übernehmen.
        zustand = neu
        return bericht
    }

    // MARK: Vorprüfung (R13)

    /// Mappen (Kennung), in die keine Notiz neu hinein darf — weder neu noch verschoben,
    /// auch nicht über „Ordner übernehmen“ oder „Wieder einlesen“. Leer: keine Regel.
    var gesperrteMappen: Set<String> = []
    /// Eine Mappe, an der in der App noch Notizen hängen, darf nicht gelöscht werden.
    var mappenMitNotizenSchuetzen = false

    /// Zusätzliche Folge-Ablehnungen der Vorprüfung: Kennung → (Grund, Ursache) — für
    /// `pruefeVorabMitFolgen` (K12). Gilt nur für Zeilen, die eingelesen würden.
    var vorabFolgen: [String: (grund: String, folgeVon: String)] = [:]

    /// Wie `pruefeVorab`, dazu `vorabFolgen` als Folge-Ablehnungen (K12).
    func pruefeVorabMitFolgen(_ auftrag: OrdnerVorpruefAuftrag<TestDokument>) async -> [OrdnerKennung: OrdnerVorabGrund] {
        var gruende = await pruefeVorab(auftrag).mapValues { OrdnerVorabGrund($0) }
        for zeile in auftrag.einlesen {
            guard let folge = vorabFolgen[zeile.zeile.kennung.text] else { continue }
            gruende[zeile.zeile.kennung] = OrdnerVorabGrund(folge.grund, folgeVon: [OrdnerKennung(folge.folgeVon)])
        }
        return gruende
    }

    /// Regeln, die den Bestand brauchen. Ohne gesetzte Regel lehnt sie nichts ab.
    func pruefeVorab(_ auftrag: OrdnerVorpruefAuftrag<TestDokument>) async -> [OrdnerKennung: String] {
        var gruende: [OrdnerKennung: String] = [:]
        for zeile in auftrag.einlesen {
            let objekt = zeile.ordner
            guard objekt.art == TestArt.notiz, let mappe = objekt.eltern, gesperrteMappen.contains(mappe.text),
                  zeile.app?.eltern != mappe else { continue }
            let titel = zustand.mappen[mappe.text]?.titel ?? mappe.text
            gruende[zeile.zeile.kennung] = "Die Mappe „\(titel)“ ist gesperrt; Notizen dürfen nicht hinein."
        }
        if mappenMitNotizenSchuetzen {
            for zeile in auftrag.loeschen where zeile.app.art == TestArt.mappe {
                let anzahl = zustand.notizen.values.count { $0.mappe == zeile.app.kennung.text }
                if anzahl > 0 {
                    gruende[zeile.zeile.kennung] = "Die Mappe enthält in der App noch \(anzahl) Notiz(en)."
                }
            }
        }
        return gruende
    }
}
