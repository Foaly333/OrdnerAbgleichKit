//
//  OrdnerGeteilteDateienTests.swift
//  OrdnerAbgleichCoreKitTests
//
//  Geteilte Blob-Dateien (R12) und Manifest-Zusatzfelder — Vorhaben
//  `2026-12-kit-kern`, K8. Zwei Notizen nennen dasselbe inhaltsadressierte Bild
//  `bilder/<hash>.bin`; jeweils gegen einen temporären Ordner und die Speicher-Ablage.
//

import Foundation
import Testing
import OrdnerAbgleichCoreKit
@testable import OrdnerAbgleichTestHilfen

@Suite("Geteilte Dateien und Manifest-Zusatz")
@MainActor
struct OrdnerGeteilteDateienTests {

    static let n1 = "mappen/Alpha/Erste.notiz/notiz.yaml"
    static let n2 = "mappen/Alpha/Zweite.notiz/notiz.yaml"
    static let x = Data(repeating: 5, count: 100)
    static let y = Data(repeating: 6, count: 120)
    static let z = Data(repeating: 8, count: 90)
    static var bild: String { TestBild.pfad(x) }

    /// Beispielbestand; Notiz 1 und 2 teilen das Bild X.
    static var geteilt: TestZustand {
        var z = K.beispiel
        z.notizen[K.notiz1]?.bilder = [x]
        z.notizen[K.notiz2]?.bilder = [x]
        return z
    }

    private func umgebung(_ art: AblageArt) async throws -> TestUmgebung {
        let u = try TestUmgebung(art, Self.geteilt)
        try await u.schreibe()
        #expect(u.daten(Self.bild) == Self.x)
        return u
    }

    private func nichtGeschrieben(_ hinweise: [String]) -> [String] {
        hinweise.filter { $0.contains("nicht geschrieben") || $0.contains("nicht vollständig") }
    }

    private func imPapierkorb(_ u: TestUmgebung, _ pfad: String) throws -> Bool {
        try u.pfade().contains { $0.hasPrefix(".papierkorb/") && $0.hasSuffix("/" + pfad) }
    }

    // MARK: In der App

    @Test("In der App gelöscht: Die geteilte Datei bleibt, solange eine Notiz sie nennt; danach Papierkorb",
          arguments: AblageArt.allCases)
    func inAppGeloescht(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        u.domaene.zustand.notizen[K.notiz1] = nil

        // Ohne Entscheidung: Notiz 1 unangetastet, Notiz 2 nicht blockiert.
        var plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz1: "inAppGeloescht"])
        let offen = try await u.wendeAn(plan)
        #expect(nichtGeschrieben(offen.hinaus.hinweise).isEmpty, "\(offen.hinaus.hinweise)")
        #expect(u.daten(Self.bild) == Self.x)

        // Im Ordner entfernen: Notiz 2 nennt das Bild noch.
        plan = try await u.plane()
        let erstes = try await u.wendeAn(plan, entscheidungen: OrdnerEntscheidungen([OrdnerKennung(K.notiz1): .imOrdnerEntfernen]))
        #expect(u.text(Self.n1) == nil)
        #expect(u.daten(Self.bild) == Self.x)
        #expect(!erstes.hinaus.imOrdnerEntfernt.contains(Self.bild))
        #expect(nichtGeschrieben(erstes.hinaus.hinweise).isEmpty, "\(erstes.hinaus.hinweise)")
        #expect(try await u.plane().alleUnveraendert)

        // Auch Notiz 2 gelöscht: Jetzt nennt keine das Bild mehr.
        u.domaene.zustand.notizen[K.notiz2] = nil
        plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz2: "inAppGeloescht"])
        let zweites = try await u.wendeAn(plan, entscheidungen: OrdnerEntscheidungen([OrdnerKennung(K.notiz2): .imOrdnerEntfernen]))
        #expect(zweites.hinaus.imOrdnerEntfernt.contains(Self.bild))
        #expect(u.daten(Self.bild) == nil)
        #expect(try imPapierkorb(u, Self.bild))
        let danach = try await u.plane()
        #expect(danach.alleUnveraendert, "\(u.abweichungen(danach))")
    }

    @Test("In der App nicht mehr genannt: Die geteilte Datei bleibt bis zur letzten Notiz", arguments: AblageArt.allCases)
    func nichtMehrGenannt(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        u.domaene.zustand.notizen[K.notiz1]?.bilder = []

        #expect(u.abweichungen(try await u.plane()) == [K.notiz1: "hinaus.geaendert"])
        let erstes = try await u.schreibe()
        #expect(!erstes.entfernt.contains(Self.bild))
        #expect(u.daten(Self.bild) == Self.x)
        #expect(u.text(Self.n1)?.contains("bilder") == false)
        #expect(try await u.plane().alleUnveraendert)

        u.domaene.zustand.notizen[K.notiz2]?.bilder = []
        let zweites = try await u.schreibe()
        #expect(zweites.entfernt == [Self.bild])
        #expect(u.daten(Self.bild) == nil)
        #expect(try imPapierkorb(u, Self.bild))
        #expect(try await u.plane().alleUnveraendert)
    }

    // MARK: Außen

    @Test("Außen eine der Notizen gelöscht: Die geteilte Datei bleibt — mit und ohne „In der App löschen“",
          arguments: AblageArt.allCases, [nil, OrdnerEntscheidung.inAppLoeschen])
    func aussenGeloescht(art: AblageArt, entscheidung: OrdnerEntscheidung?) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        try u.entferne("mappen/Alpha/Erste.notiz")

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz1: "aussenGeloescht"])
        let je = entscheidung.map { [OrdnerKennung(K.notiz1): $0] } ?? [:]
        let ergebnis = try await u.wendeAn(plan, entscheidungen: OrdnerEntscheidungen(je))
        #expect(u.daten(Self.bild) == Self.x)
        #expect(!ergebnis.hinaus.entfernt.contains(Self.bild))
        #expect(nichtGeschrieben(ergebnis.hinaus.hinweise).isEmpty, "\(ergebnis.hinaus.hinweise)")
        #expect(u.domaene.zustand.notizen[K.notiz2]?.bilder == [Self.x])

        let danach = try await u.plane()
        if entscheidung == nil {
            #expect(u.domaene.zustand.notizen[K.notiz1] != nil)
            #expect(u.abweichungen(danach) == [K.notiz1: "aussenGeloescht"])
        } else {
            #expect(u.domaene.zustand.notizen[K.notiz1] == nil)
            #expect(danach.alleUnveraendert, "\(u.abweichungen(danach))")
        }
    }

    @Test("Konflikt bei einer Notiz: Die andere wird abgeglichen, die geteilte Datei weder entfernt noch als blockiert gemeldet",
          arguments: AblageArt.allCases, [false, true])
    func konfliktBeiEiner(art: AblageArt, andereLaesstBildFallen: Bool) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        try u.ersetze(Self.n1, "text: Eins", "text: Eins außen")
        u.domaene.zustand.notizen[K.notiz1]?.text = "Eins innen"
        u.domaene.zustand.notizen[K.notiz2]?.text = "Zwei neu"
        if andereLaesstBildFallen { u.domaene.zustand.notizen[K.notiz2]?.bilder = [] }

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz1: "konflikt", K.notiz2: "hinaus.geaendert"])
        let ergebnis = try await u.schreibe()
        #expect(nichtGeschrieben(ergebnis.hinweise).isEmpty, "\(ergebnis.hinweise)")
        #expect(u.text(Self.n2)?.contains("Zwei neu") == true)
        #expect(u.text(Self.n1)?.contains("Eins außen") == true, "Konflikt unangetastet")
        #expect(u.daten(Self.bild) == Self.x, "Notiz 1 nennt das Bild im Ordner noch")
        #expect(!ergebnis.entfernt.contains(Self.bild))
        #expect(try !imPapierkorb(u, Self.bild))

        let danach = try await u.plane()
        #expect(u.abweichungen(danach) == [K.notiz1: "konflikt"], "Notiz 2 ist abgeglichen")
    }

    @Test("Geteilte Datei außen ersetzt: beide Notizen herein, danach unverändert; die alte Datei wandert in den Papierkorb",
          arguments: AblageArt.allCases)
    func aussenErsetzt(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        try u.schreibe(TestBild.pfad(Self.y), daten: Self.y)
        try u.ersetze(Self.n1, TestBild.name(Self.x), TestBild.name(Self.y))
        try u.ersetze(Self.n2, TestBild.name(Self.x), TestBild.name(Self.y))

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz1: "herein.geaendert", K.notiz2: "herein.geaendert"])
        // Die alte Datei nennt im Ordner keine Notiz mehr, in der App aber noch beide; sie
        // „bleibt“ also nicht liegen, sondern wandert nach dem Einlesen in den Papierkorb (K10).
        #expect(plan.nichtZugeordnet.isEmpty, "\(plan.nichtZugeordnet)")
        try await u.wendeAn(plan)
        #expect(u.domaene.zustand.notizen[K.notiz1]?.bilder == [Self.y])
        #expect(u.domaene.zustand.notizen[K.notiz2]?.bilder == [Self.y])
        #expect(u.daten(TestBild.pfad(Self.y)) == Self.y)
        #expect(u.daten(Self.bild) == nil)
        #expect(try imPapierkorb(u, Self.bild))

        let danach = try await u.plane()
        #expect(danach.alleUnveraendert, "\(u.abweichungen(danach))")
        #expect(danach.nichtZugeordnet.isEmpty)
    }

    @Test("Hash-Schutz: Die alte geteilte Datei, außen verändert, bleibt liegen", arguments: AblageArt.allCases)
    func aussenErsetztAlteVeraendert(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        try u.schreibe(TestBild.pfad(Self.y), daten: Self.y)
        try u.schreibe(Self.bild, daten: Self.z)
        try u.ersetze(Self.n1, TestBild.name(Self.x), TestBild.name(Self.y))
        try u.ersetze(Self.n2, TestBild.name(Self.x), TestBild.name(Self.y))

        try await u.wendeAn(try await u.plane())
        #expect(u.daten(Self.bild) == Self.z, "nicht mehr der Inhalt, den die App geschrieben hat")
        #expect(try !imPapierkorb(u, Self.bild))
        let danach = try await u.plane()
        #expect(danach.alleUnveraendert, "\(u.abweichungen(danach))")
        #expect(danach.nichtZugeordnet == [Self.bild])
    }

    @Test("Stand: Beide Notizen führen die geteilte Datei mit Hash; außen überschrieben kommt sie herein statt überschrieben zu werden",
          arguments: AblageArt.allCases)
    func standUndHashSchutz(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        let stand = try #require(u.standStore.lade(fuer: u.ablage.standSchluessel).stand)
        #expect(stand.objekte[K.notiz1]?.dateien[Self.bild] == OrdnerHash.hex(Self.x))
        #expect(stand.objekte[K.notiz2]?.dateien[Self.bild] == OrdnerHash.hex(Self.x))

        // Außen unter demselben Namen überschrieben.
        try u.schreibe(Self.bild, daten: Self.z)
        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz1: "herein.geaendert", K.notiz2: "herein.geaendert"])
        try await u.schreibe()
        #expect(u.daten(Self.bild) == Self.z, "„In Ordner schreiben“ überschreibt nicht")

        // Eingelesen: Die App legt den Inhalt unter seinem Namen ab (verschoben statt kopiert).
        let ergebnis = try await u.wendeAn(try await u.plane())
        #expect(u.domaene.zustand.notizen[K.notiz1]?.bilder == [Self.z])
        #expect(ergebnis.hinaus.verschoben == [OrdnerVerschiebung(von: Self.bild, nach: TestBild.pfad(Self.z))])
        #expect(u.daten(TestBild.pfad(Self.z)) == Self.z)
        #expect(u.daten(Self.bild) == nil)
        let danach = try await u.plane()
        #expect(danach.alleUnveraendert, "\(u.abweichungen(danach))")
        let neu = try #require(u.standStore.lade(fuer: u.ablage.standSchluessel).stand)
        #expect(neu.objekte[K.notiz1]?.dateien[TestBild.pfad(Self.z)] == OrdnerHash.hex(Self.z))
        #expect(neu.objekte[K.notiz2]?.dateien[TestBild.pfad(Self.z)] == OrdnerHash.hex(Self.z))
    }

    // MARK: Manifest

    @Test("Manifest-Zusatzfelder: nach formatVersion, sortiert, beim Lesen übergangen, ohne Einfluss auf die Signaturen",
          arguments: AblageArt.allCases)
    func manifestZusatz(art: AblageArt) async throws {
        let mit = OrdnerAbgleichKonfiguration(grosseDateiAb: 64,
                                              manifestZusatz: ["schema": "notizen-1", "app": "Test: App", "formatVersion": "9"])
        #expect(OrdnerAbgleichKonfiguration().manifestZusatz.isEmpty)
        let u = try TestUmgebung(art, konfiguration: mit)
        defer { u.aufraeumen() }
        try await u.schreibe()
        let text = try #require(u.text("ordner.yaml"))
        #expect(text.hasPrefix("formatVersion: 1\napp: "), "\(text)")
        #expect(text.hasSuffix("schema: notizen-1\n"), "\(text)")
        #expect(!text.contains("9"))
        struct Manifest: Decodable { var formatVersion: Int; var app: String; var schema: String }
        let gelesen = try OrdnerYAML.dekodiere(Manifest.self, aus: Data(text.utf8))
        #expect(gelesen.formatVersion == 1 && gelesen.app == "Test: App" && gelesen.schema == "notizen-1")
        #expect(try await u.plane().alleUnveraendert)

        // Ohne Zusatz: dieselben Signaturen im Stand, nur das Manifest ändert sich.
        let ohne = try TestUmgebung(art)
        defer { ohne.aufraeumen() }
        try await ohne.schreibe()
        let a = try #require(u.standStore.lade(fuer: u.ablage.standSchluessel).stand)
        let b = try #require(ohne.standStore.lade(fuer: ohne.ablage.standSchluessel).stand)
        #expect(a.objekte.mapValues(\.signaturAlles) == b.objekte.mapValues(\.signaturAlles))

        // Fremde Felder im Manifest werden beim Lesen übergangen.
        try ohne.schreibe("ordner.yaml", "formatVersion: 1\nfremd: x\n")
        let plan = try await ohne.plane()
        #expect(plan.alleUnveraendert)
        #expect(plan.hinweise.isEmpty, "\(plan.hinweise)")
    }
}
