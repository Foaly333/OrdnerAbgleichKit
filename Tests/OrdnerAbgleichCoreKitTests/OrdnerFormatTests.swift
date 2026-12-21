//
//  OrdnerFormatTests.swift
//  OrdnerAbgleichCoreKitTests
//
//  Namen, Kennungen, Kanon und Signaturen, YAML-Hülle, Dateiinhalte.
//

import Foundation
import Testing
@testable import OrdnerAbgleichCoreKit
@testable import OrdnerAbgleichTestHilfen

@Suite("Namen")
struct OrdnerNamenTests {

    @Test("Titel werden zu Ordner- und Dateinamen bereinigt", arguments: [
        ("Türme von Hanoi", "Türme von Hanoi"),
        ("Brüche: Teil 1/2", "Brüche- Teil 1-2"),
        ("  Rand  ", "Rand"),
        ("Zeile\nzwei\tdrei", "Zeile-zwei-drei"),
        ("", "unbenannt"),
        ("   ", "unbenannt"),
        (".versteckt", "-versteckt"),
        ("..", "--"),
        ("Mu\u{0308}ll", "M\u{00FC}ll"),
    ])
    func bereinigt(titel: String, erwartet: String) {
        #expect(OrdnerNamen.bereinigt(titel) == erwartet)
    }

    @Test("Lange Titel werden auf 80 Zeichen gekürzt, ohne Leerraum am Ende")
    func bereinigt_kuerztAuf80Zeichen() {
        let lang = String(repeating: "a", count: 79) + " " + String(repeating: "b", count: 30)
        #expect(OrdnerNamen.bereinigt(lang) == String(repeating: "a", count: 79))
        #expect(OrdnerNamen.bereinigt(String(repeating: "ü", count: 100)).count == 80)
    }

    @Test("Gleichnamige im selben Ordner bekommen das Kürzel ihrer Kennung", arguments: [
        [("Hanoi", "AB120000-0000-0000-0000-000000000001", ".notiz", "Hanoi.notiz"),
         ("Hanoi", "CD340000-0000-0000-0000-000000000002", ".notiz", "Hanoi ~CD34.notiz"),
         ("hanoi", "EF560000-0000-0000-0000-000000000003", ".notiz", "hanoi ~EF56.notiz")],
        [("Hanoi", "AB120000-0000-0000-0000-000000000001", ".notiz", "Hanoi.notiz"),
         ("Hanoi", "CD340000-0000-0000-0000-000000000002", ".mappe", "Hanoi.mappe"),
         ("Hanoi", "EF560000-0000-0000-0000-000000000003", "", "Hanoi")],
        [("Plan", "AAAA1111-0000-0000-0000-000000000001", ".plan", "Plan.plan"),
         ("Plan", "AAAA2222-0000-0000-0000-000000000002", ".plan", "Plan ~AAAA.plan"),
         ("Plan", "AAAA3333-0000-0000-0000-000000000003", ".plan", "Plan ~AAAA3333.plan")],
    ])
    func vergabe_kollision(faelle: [(String, String, String, String)]) throws {
        var vergabe = OrdnerNamenVergabe()
        for (titel, kennung, endung, erwartet) in faelle {
            let uuid = try #require(UUID(uuidString: kennung))
            #expect(vergabe.vergib(titel: titel, uuid: uuid, endung: endung) == erwartet)
        }
    }

    @Test("Reservierte Namen gelten als belegt; freie Kennungen (Datum) gehen auch")
    func vergabe_reserviert() throws {
        var vergabe = OrdnerNamenVergabe(reserviert: ["thema.yaml"])
        let uuid = try #require(UUID(uuidString: "12345678-0000-0000-0000-000000000000"))
        #expect(vergabe.vergib(titel: "Thema", uuid: uuid, endung: ".yaml") == "Thema ~1234.yaml")
        var tage = OrdnerNamenVergabe()
        #expect(tage.vergib(titel: "Montag", kennung: "2026-12-21", endung: ".tag") == "Montag.tag")
        #expect(tage.vergib(titel: "Montag", kennung: "2026-12-28", endung: ".tag") == "Montag ~2026.tag")
    }

    @Test("Pfade: Ordner, Name, Tiefe; unsichere relative Pfade erkannt")
    func pfade() {
        #expect(OrdnerPfad.ordner(von: "a/b/c.yaml") == "a/b")
        #expect(OrdnerPfad.ordner(von: "c.yaml") == "")
        #expect(OrdnerPfad.name(von: "a/b/c.yaml") == "c.yaml")
        #expect(OrdnerPfad.tiefe("a/b/c.yaml") == 3)
        #expect(OrdnerPfad.istSicher("a/b.png"))
        #expect(!OrdnerPfad.istSicher("../b.png"))
        #expect(!OrdnerPfad.istSicher("/etc/passwd"))
    }
}

@Suite("Kennung, Kanon, Signatur")
struct OrdnerSignaturTests {

    @Test("Kennung: UUID, Datei, freier Text; vorläufige Kennung stabil je Pfad")
    func kennung() throws {
        let uuid = UUID()
        #expect(OrdnerKennung(uuid).uuid == uuid)
        #expect(OrdnerKennung.datei("a/b.txt").dateiPfad == "a/b.txt")
        #expect(OrdnerKennung("tag:2026-12-21").uuid == nil)
        #expect(OrdnerKennung.vorlaeufig(fuer: "x/notiz.yaml") == OrdnerKennung.vorlaeufig(fuer: "x/notiz.yaml"))
        #expect(OrdnerKennung.vorlaeufig(fuer: "x/notiz.yaml") != OrdnerKennung.vorlaeufig(fuer: "y/notiz.yaml"))
        #expect(OrdnerKennung.vorlaeufig(fuer: "x/notiz.yaml").uuid != nil)
        let json = try JSONEncoder().encode(OrdnerKennung("abc"))
        #expect(String(data: json, encoding: .utf8) == "\"abc\"")
    }

    @Test("Kanonische Form: Schlüssel sortiert, Sonderzeichen maskiert")
    func kanon_serialisiert() {
        let kanon = OrdnerKanon.objekt(["b": .liste([.text("x\"y"), .null]), "a": .text("z\\\n")])
        #expect(kanon.serialisiert() == "{\"a\":\"z\\\\\\u000a\",\"b\":[\"x\\\"y\",null]}")
    }

    @Test("Menge ist unabhängig von der Reihenfolge, Liste nicht")
    func kanon_menge() {
        #expect(OrdnerKanon.menge([.text("b"), .text("a")]) == OrdnerKanon.menge([.text("a"), .text("b")]))
        #expect(OrdnerKanon.liste([.text("b"), .text("a")]) != OrdnerKanon.liste([.text("a"), .text("b")]))
    }

    @MainActor
    @Test("Signaturen: Lesehilfe nur in „alles“; Lage (Eltern) in beiden, aber nicht im Inhalt")
    func signaturen() throws {
        let domaene = TestDomaene()
        func objekt(sieheTitel: String?, eltern: String?) -> OrdnerObjekt<TestDokument> {
            var o = OrdnerObjekt<TestDokument>(
                kennung: OrdnerKennung("n"), art: TestArt.notiz, titel: "N", pfad: "n/notiz.yaml",
                eltern: eltern.map(OrdnerKennung.init),
                dokument: .notiz(TestNotizDokument(text: "t", siehe: [TestSiehe(kennung: "z", titel: sieheTitel)], anhaenge: [:])),
                dateien: [:])
            OrdnerSignatur.versehe(&o, domaene: domaene)
            return o
        }
        let basis = objekt(sieheTitel: "Z", eltern: "a")
        let andereHilfe = objekt(sieheTitel: "anders", eltern: "a")
        let verschoben = objekt(sieheTitel: "Z", eltern: "b")
        #expect(basis.signaturLesbar == andereHilfe.signaturLesbar)
        #expect(basis.signaturAlles != andereHilfe.signaturAlles)
        #expect(basis.signaturLesbar != verschoben.signaturLesbar)
        #expect(basis.signaturInhalt == verschoben.signaturInhalt)
        #expect(basis.signaturAlles.count == 64)
    }
}

@Suite("Dateiinhalt und YAML")
struct OrdnerInhaltTests {

    @Test("Träger Inhalt: Hash sofort, Bytes erst auf Anfrage; Gleichheit über den Hash")
    func traege() throws {
        let daten = Data("hallo".utf8)
        let zaehler = LadeZaehler()
        let traege = OrdnerDateiInhalt(hash: OrdnerHash.hex(daten), groesse: daten.count) {
            zaehler.zaehle()
            return daten
        }
        #expect(traege.istTraege)
        #expect(zaehler.anzahl == 0)
        #expect(traege == OrdnerDateiInhalt(daten))
        #expect(try traege.daten() == daten)
        #expect(zaehler.anzahl == 1)
        #expect(OrdnerDateiInhalt(text: "hallo").text == "hallo")
    }

    @Test("Datei: unter der Schwelle im Speicher, darüber mit URL; Hash gestreamt gleich")
    func datei() throws {
        let ordner = FileManager.default.temporaryDirectory.appending(path: "OrdnerInhalt-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }
        let gross = Data((0..<3_000_000).map { UInt8($0 % 251) })
        let url = ordner.appending(path: "gross.bin")
        try gross.write(to: url)
        let inhalt = try OrdnerDateiInhalt.lies(datei: url, grosseDateiAb: 1 << 20)
        #expect(inhalt.istTraege)
        #expect(inhalt.hash == OrdnerHash.hex(gross))
        #expect(inhalt.groesse == gross.count)
        #expect(try OrdnerDateiInhalt.lies(datei: url, grosseDateiAb: 1 << 30).istTraege == false)
    }

    @Test("YAML: Rundlauf, mehrzeiliger Text als Block, Kennung trotz Fehler per Nachsicht")
    func yaml() throws {
        struct D: Codable, Equatable { var kennung: String; var text: String }
        let d = D(kennung: "11111111-0000-0000-0000-000000000000", text: "Zeile 1\nZeile 2")
        let daten = try OrdnerYAML.kodiere(d)
        #expect(String(data: daten, encoding: .utf8)?.contains("|") == true)
        #expect(try OrdnerYAML.dekodiere(D.self, aus: daten) == d)
        let kaputt = Data("kennung: 11111111-0000-0000-0000-000000000000\ntext: [offen\n".utf8)
        #expect(OrdnerYAML.kennungNachsicht(kaputt, kennungsFeld: "kennung")?.uuidString == "11111111-0000-0000-0000-000000000000")
        #expect(throws: (any Error).self) { try OrdnerYAML.dekodiere(D.self, aus: kaputt) }
    }
}
