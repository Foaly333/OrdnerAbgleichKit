//
//  OrdnerStandUndAblageTests.swift
//  OrdnerAbgleichCoreKitTests
//
//  Stand-Store, Ablagen und die Schutzregeln des Schreibers (Hash vor Überschreiben
//  und Entfernen, Papierkorb).
//

import Foundation
import Testing
@testable import OrdnerAbgleichCoreKit
@testable import OrdnerAbgleichTestHilfen

@Suite("Stand")
struct OrdnerStandTests {

    private let verzeichnis = FileManager.default.temporaryDirectory
        .appending(path: "OrdnerStandTest-\(UUID().uuidString)", directoryHint: .isDirectory)
    private let ordner = "/tmp/Abgleich/Ordner"

    private func beispiel() -> OrdnerAbgleichStand {
        OrdnerAbgleichStand(ordner: ordner, zeitpunkt: Date(timeIntervalSince1970: 1_795_000_000), objekte: [
            "a": OrdnerStandEintrag(art: "notiz", pfad: "a/notiz.yaml", signaturAlles: "1", signaturLesbar: "2",
                                    dateien: ["a/notiz.yaml": "h"]),
        ])
    }

    @Test("Roundtrip: gespeichert und geladen gleich; ohne Datei kein Stand; verwerfen entfernt ihn")
    func roundtrip() throws {
        defer { try? FileManager.default.removeItem(at: verzeichnis) }
        let store = OrdnerAbgleichStandStore(verzeichnis: verzeichnis)
        #expect(store.lade(fuer: ordner) == .keiner)
        let stand = beispiel()
        #expect(try store.speichere(stand, fuer: ordner) == nil)
        #expect(store.lade(fuer: ordner) == .geladen(stand))
        #expect(stand.kennungen == [OrdnerKennung("a")])
        #expect(stand[OrdnerKennung("a")]?.art == "notiz")
        try store.verwirf(fuer: ordner)
        #expect(store.lade(fuer: ordner) == .keiner)
        try store.verwirf(fuer: ordner)
    }

    @Test("Unlesbarer Stand gilt als kein Stand, wird gemeldet und beim Speichern beiseitegelegt")
    func unlesbar_beiseitegelegt() throws {
        defer { try? FileManager.default.removeItem(at: verzeichnis) }
        let store = OrdnerAbgleichStandStore(verzeichnis: verzeichnis)
        try FileManager.default.createDirectory(at: verzeichnis, withIntermediateDirectories: true)
        try Data("kein json".utf8).write(to: store.datei(fuer: ordner))
        guard case .unbrauchbar(let grund) = store.lade(fuer: ordner) else {
            Issue.record("nicht als unbrauchbar erkannt")
            return
        }
        #expect(grund.contains("nicht lesbar"))
        let beiseite = try #require(try store.speichere(beispiel(), fuer: ordner))
        #expect(beiseite.contains("unbrauchbar"))
        #expect(try Data(contentsOf: verzeichnis.appending(path: beiseite)) == Data("kein json".utf8))
        #expect(store.lade(fuer: ordner) == .geladen(beispiel()))
    }

    @Test("Zu neuer Stand gilt als kein Stand und wird gemeldet")
    func zuNeu() throws {
        defer { try? FileManager.default.removeItem(at: verzeichnis) }
        let store = OrdnerAbgleichStandStore(verzeichnis: verzeichnis)
        try FileManager.default.createDirectory(at: verzeichnis, withIntermediateDirectories: true)
        try Data("{\"formatVersion\": 99}".utf8).write(to: store.datei(fuer: ordner))
        guard case .unbrauchbar(let grund) = store.lade(fuer: ordner) else {
            Issue.record("nicht als unbrauchbar erkannt")
            return
        }
        #expect(grund.contains("Formatversion 99"))
    }

    @Test("Beiseitelegen mit Anlass; je Ordner bleiben nur die jüngsten 5")
    func beiseitegelegte_begrenzt() throws {
        defer { try? FileManager.default.removeItem(at: verzeichnis) }
        let store = OrdnerAbgleichStandStore(verzeichnis: verzeichnis)
        #expect(try store.legeBeiseite(fuer: ordner, anlass: "verworfen", zeitpunkt: .now) == nil)
        var namen: [String] = []
        for n in 1...8 {
            try store.speichere(beispiel(), fuer: ordner)
            namen.append(try #require(try store.legeBeiseite(fuer: ordner, anlass: "verworfen",
                                                             zeitpunkt: Date(timeIntervalSince1970: Double(1_795_000_000 + n)))))
        }
        #expect(namen.first == OrdnerAbgleichStandStore.schluessel(fuer: ordner) + ".verworfen-1795000001.json")
        #expect(store.beiseitegelegte(fuer: ordner) == Array(namen.suffix(5).reversed()))
        #expect(store.lade(fuer: ordner) == .keiner)
    }

    @Test("Schlüssel: 32 Zeichen, je Ordner verschieden; Ablagen liefern ihren Schlüssel ohne Schrägstrich am Ende")
    func schluessel() {
        let a = OrdnerAbgleichStandStore.schluessel(fuer: "/a/b")
        #expect(a.count == 32)
        #expect(a != OrdnerAbgleichStandStore.schluessel(fuer: "/a/c"))
        let mit = OrdnerDateisystemAblage(url: URL(filePath: "/a/b/", directoryHint: .isDirectory)).standSchluessel
        let ohne = OrdnerDateisystemAblage(url: URL(filePath: "/a/b")).standSchluessel
        #expect(mit == ohne)
        #expect(OrdnerSpeicherAblage(name: "x").standSchluessel == "speicher:x")
    }
}

@Suite("Ablage und Schreiber")
struct OrdnerSchreiberTests {

    private static func ablage(_ art: AblageArt, _ dateien: [String: String]) throws -> (any OrdnerAblage, () -> Void) {
        switch art {
        case .speicher:
            return (OrdnerSpeicherAblage(dateien: dateien.mapValues { Data($0.utf8) }), {})
        case .ordner:
            let url = FileManager.default.temporaryDirectory.appending(path: "OrdnerSchreiber-\(UUID().uuidString)")
            for (pfad, text) in dateien {
                let ziel = url.appending(path: pfad)
                try FileManager.default.createDirectory(at: ziel.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(text.utf8).write(to: ziel)
            }
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return (OrdnerDateisystemAblage(url: url), { try? FileManager.default.removeItem(at: url) })
        }
    }

    private static func texte(_ ablage: any OrdnerAblage) throws -> [String: String] {
        try ablage.liesBestand(OrdnerLeseRegeln()).mapValues { $0.text ?? "?" }
    }

    @Test("Leseregeln: Papierkorb, .git und ignorierte Namen übergangen; Wurzelordner begrenzen", arguments: AblageArt.allCases)
    func leseregeln(art: AblageArt) throws {
        let (ablage, weg) = try Self.ablage(art, [
            "a/x.yaml": "x", ".papierkorb/l/a.yaml": "p", ".git/config": "g", "b/.DS_Store": "d", "c/y.yaml": "y",
        ])
        defer { weg() }
        let regeln = OrdnerAbgleichKonfiguration().leseRegeln
        #expect(Set(try ablage.liesBestand(regeln).keys) == ["a/x.yaml", "c/y.yaml"])
        var nurA = regeln
        nurA.wurzelOrdner = ["a"]
        #expect(Set(try ablage.liesBestand(nurA).keys) == ["a/x.yaml"])
    }

    @Test("Überschreiben nur, wenn die Datei seit dem Lesen unverändert ist", arguments: AblageArt.allCases)
    func ueberschreibenNurUnveraendert(art: AblageArt) throws {
        let (ablage, weg) = try Self.ablage(art, ["a.txt": "jetzt anders", "b.txt": "alt"])
        defer { weg() }
        var auftrag = OrdnerHinausAuftrag()
        auftrag.papierkorb = ".papierkorb/lauf"
        auftrag.schreiben = ["a.txt": OrdnerDateiInhalt(text: "neu"), "b.txt": OrdnerDateiInhalt(text: "neu"),
                             "c.txt": OrdnerDateiInhalt(text: "neu")]
        auftrag.abbildPfade = Set(auftrag.schreiben.keys)
        auftrag.gelesen = ["a.txt": OrdnerHash.hex("beim Lesen"), "b.txt": OrdnerHash.hex("alt")]

        let ergebnis = try OrdnerSchreiber.fuehreAus(auftrag, in: ablage, regeln: OrdnerLeseRegeln(), fortschritt: nil)
        #expect(ergebnis.nichtGeschrieben == ["a.txt"])
        #expect(ergebnis.geschrieben == ["b.txt", "c.txt"])
        #expect(ergebnis.hinweise.contains { $0.contains("seit dem Lesen geändert") && $0.contains("überschrieben") })
        #expect(try Self.texte(ablage) == ["a.txt": "jetzt anders", "b.txt": "neu", "c.txt": "neu"])
    }

    @Test("Entfernen nur mit erwartetem Hash, und nur in den Papierkorb; Sichern kopiert vorher", arguments: AblageArt.allCases)
    func entfernenNurMitHash(art: AblageArt) throws {
        let (ablage, weg) = try Self.ablage(art, ["d/alt.txt": "alt", "d/geaendert.txt": "geändert", "k.txt": "Ordner"])
        defer { weg() }
        var auftrag = OrdnerHinausAuftrag()
        auftrag.papierkorb = ".papierkorb/lauf"
        auftrag.entfernen = ["d/alt.txt": OrdnerHash.hex("alt"), "d/geaendert.txt": OrdnerHash.hex("erwartet")]
        auftrag.schreiben = ["k.txt": OrdnerDateiInhalt(text: "App")]
        auftrag.gelesen = ["k.txt": OrdnerHash.hex("Ordner"), "d/alt.txt": OrdnerHash.hex("alt"),
                           "d/geaendert.txt": OrdnerHash.hex("geändert")]
        auftrag.sichern = ["k.txt"]
        auftrag.abbildPfade = ["k.txt"]

        let ergebnis = try OrdnerSchreiber.fuehreAus(auftrag, in: ablage, regeln: OrdnerLeseRegeln(), fortschritt: nil)
        #expect(ergebnis.entfernt == ["d/alt.txt"])
        #expect(ergebnis.gesichert == ["k.txt"])
        #expect(ergebnis.papierkorb == ".papierkorb/lauf")
        #expect(ergebnis.ueberzaehlig == ["d/geaendert.txt"])
        #expect(ergebnis.hinweise.contains { $0.contains("„d/geaendert.txt“") && $0.contains("nicht entfernt") })
        #expect(try Self.texte(ablage) == [
            "d/geaendert.txt": "geändert", "k.txt": "App",
            ".papierkorb/lauf/d/alt.txt": "alt", ".papierkorb/lauf/k.txt": "Ordner",
        ])
    }

    @Test("Verschieben statt kopieren: alte Datei mit gleichem Inhalt wandert an den neuen Pfad", arguments: AblageArt.allCases)
    func verschiebenStattKopieren(art: AblageArt) throws {
        let (ablage, weg) = try Self.ablage(art, ["alt/bild.bin": "BILD"])
        defer { weg() }
        var auftrag = OrdnerHinausAuftrag()
        auftrag.papierkorb = ".papierkorb/lauf"
        let zaehler = LadeZaehler()
        auftrag.schreiben = ["neu/bild.bin": OrdnerDateiInhalt(hash: OrdnerHash.hex("BILD")) {
            zaehler.zaehle()
            return Data("BILD".utf8)
        }]
        auftrag.entfernen = ["alt/bild.bin": OrdnerHash.hex("BILD")]
        auftrag.gelesen = ["alt/bild.bin": OrdnerHash.hex("BILD")]
        auftrag.abbildPfade = ["neu/bild.bin"]

        let ergebnis = try OrdnerSchreiber.fuehreAus(auftrag, in: ablage, regeln: OrdnerLeseRegeln(), fortschritt: nil)
        #expect(ergebnis.verschoben == [OrdnerVerschiebung(von: "alt/bild.bin", nach: "neu/bild.bin")])
        #expect(ergebnis.papierkorb == nil)
        #expect(zaehler.anzahl == 0, "nichts geladen")
        #expect(try Self.texte(ablage) == ["neu/bild.bin": "BILD"])
    }
}
