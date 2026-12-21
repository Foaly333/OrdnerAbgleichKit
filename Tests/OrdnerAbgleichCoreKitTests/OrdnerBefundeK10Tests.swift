//
//  OrdnerBefundeK10Tests.swift
//  OrdnerAbgleichCoreKitTests
//
//  Befunde der ersten Simulatorprüfung beim Abnehmer (Vorhaben `2026-12-kit-kern`, K10;
//  Referenz R14): unveränderte Ordnerfassungen blockieren nicht, Folge-Ablehnungen,
//  Meldungen, verwaiste Dateien, Stand nach Folgeänderungen. Jeweils gegen einen
//  temporären Ordner und die Speicher-Ablage.
//

import Foundation
import Testing
@testable import OrdnerAbgleichCoreKit
@testable import OrdnerAbgleichTestHilfen

@Suite("Befunde K10: unverändert, Folge-Ablehnungen, Stand")
@MainActor
struct OrdnerBefundeK10Tests {

    static let erste = "mappen/Alpha/Erste.notiz/notiz.yaml"
    static let zweite = "mappen/Alpha/Zweite.notiz"
    static let dritte = "ohne-mappe/Dritte.notiz/notiz.yaml"

    private func umgebung(_ art: AblageArt, _ zustand: TestZustand = K.beispiel,
                          strengeVerweise: Bool = false) async throws -> TestUmgebung {
        let u = try TestUmgebung(art, zustand, strengeVerweise: strengeVerweise)
        try await u.schreibe()
        #expect(try await u.plane().alleUnveraendert)
        return u
    }

    private func grund(_ u: TestUmgebung, _ kennung: String, in plan: OrdnerAbgleichPlan) -> String? {
        if case .abgelehnt(let grund) = u.einordnung(kennung, in: plan) { return grund }
        return nil
    }

    // MARK: Befund 1 — unveränderte Ordnerfassung blockiert nicht

    @Test("Ziel außen gelöscht, „In der App löschen“: Verweisende sind nicht abgelehnt und werden im selben Lauf neu geschrieben",
          arguments: AblageArt.allCases)
    func zielGeloeschtSelberLauf(art: AblageArt) async throws {
        let u = try await umgebung(art, strengeVerweise: true)
        defer { u.aufraeumen() }
        u.domaene.loeschenEntferntVerweise = true
        try u.entferne(Self.zweite)

        let plan = try await u.plane()
        // Vorher: „Erste“ abgelehnt („siehe: Notiz … ist im Ordner nicht lesbar“).
        #expect(u.abweichungen(plan) == [K.notiz2: "aussenGeloescht"])

        try await u.wendeAn(plan, entscheidungen: OrdnerEntscheidungen([OrdnerKennung(K.notiz2): .inAppLoeschen]))
        #expect(u.domaene.zustand.notizen[K.notiz2] == nil)
        #expect(u.domaene.zustand.notizen[K.notiz1]?.siehe == [])
        let erste = try #require(u.text(Self.erste))
        #expect(!erste.contains(K.notiz2))

        #expect(try await u.plane().alleUnveraendert)
        // Der Stand trägt die neue Fassung: außen geändert ist „herein“, kein Konflikt.
        try u.ersetze(Self.erste, "text: Eins", "text: Eins außen")
        #expect(u.abweichungen(try await u.plane()) == [K.notiz1: "herein.geaendert"])
    }

    @Test("Schon auseinandergelaufen (Stand alt, Ordner unverändert, App geändert): Die App-Fassung wird hinausgeschrieben",
          arguments: AblageArt.allCases, [true, false])
    func auseinandergelaufen(art: AblageArt, ueberSchreiben: Bool) async throws {
        let u = try await umgebung(art, strengeVerweise: true)
        defer { u.aufraeumen() }
        // Zustand nach dem alten Fehler: Ziel in App und Ordner weg, Verweis nur noch im Ordner.
        try u.entferne(Self.zweite)
        u.domaene.zustand.notizen[K.notiz2] = nil
        u.domaene.zustand.notizen[K.notiz1]?.siehe = []

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz1: "hinaus.geaendert"])
        if ueberSchreiben {
            try await u.schreibe()
        } else {
            try await u.wendeAn(plan)
        }
        #expect(u.text(Self.erste)?.contains(K.notiz2) == false)
        #expect(try await u.plane().alleUnveraendert)
    }

    @Test("Ziel in App und Ordner weg, Verweisprüfung des Kits: unverändert Verweisendes wird hinausgeschrieben",
          arguments: AblageArt.allCases)
    func verweisPruefungDesKits(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        try u.entferne(Self.zweite)
        u.domaene.zustand.notizen[K.notiz2] = nil
        u.domaene.zustand.notizen[K.notiz1]?.siehe = []

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz1: "hinaus.geaendert"])
        try await u.wendeAn(plan)
        #expect(try await u.plane().alleUnveraendert)
    }

    @Test("Sicherheit: Eine außen geänderte, abgelehnte Fassung bleibt abgelehnt und wird nicht überschrieben",
          arguments: AblageArt.allCases)
    func geaenderteBleibtGeschuetzt(art: AblageArt) async throws {
        let u = try await umgebung(art, strengeVerweise: true)
        defer { u.aufraeumen() }
        try u.entferne(Self.zweite)
        try u.ersetze(Self.erste, "text: Eins", "text: Eins außen")
        u.domaene.zustand.notizen[K.notiz2] = nil
        u.domaene.zustand.notizen[K.notiz1]?.siehe = []

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz1: "abgelehnt"])
        try await u.schreibe()
        #expect(u.text(Self.erste)?.contains("Eins außen") == true)
        try await u.wendeAn(try await u.plane())
        #expect(u.text(Self.erste)?.contains("Eins außen") == true)
        #expect(u.abweichungen(try await u.plane()) == [K.notiz1: "abgelehnt"])
    }

    @Test("In der App gelöscht, Ordnerfassung unverändert, aber unlesbar: „Im Ordner entfernen“ geht, „Wieder einlesen“ nicht",
          arguments: AblageArt.allCases)
    func inAppGeloeschtUnlesbar(art: AblageArt) async throws {
        let u = try await umgebung(art, strengeVerweise: true)
        defer { u.aufraeumen() }
        try u.entferne(Self.zweite)
        u.domaene.zustand.notizen[K.notiz2] = nil
        u.domaene.zustand.notizen[K.notiz1] = nil

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz1: "inAppGeloescht"])
        let zeile = try #require(u.zeile(K.notiz1, in: plan))
        #expect(OrdnerEntscheidung.moeglich(fuer: zeile, in: plan) == [.imOrdnerEntfernen])
        #expect(zeile.sperrGrund?.contains("nicht lesbar") == true)

        try await u.wendeAn(plan, entscheidungen: OrdnerEntscheidungen([OrdnerKennung(K.notiz1): .imOrdnerEntfernen]))
        #expect(u.text(Self.erste) == nil)
        #expect(try await u.plane().alleUnveraendert)
    }

    // MARK: Befund 2 — Folge-Ablehnungen und alle Gründe

    @Test("Folge-Ablehnung nur an neuen abgelehnten Objekten; Verweis auf ein abgelehntes geändertes Objekt bleibt gültig",
          arguments: AblageArt.allCases)
    func folgeAblehnungen(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        let kaputt = K.k(31), haengt = K.k(32), aufGeaendertes = K.k(33), insLeere = K.k(34), unbekannt = K.k(99)
        try u.schreibe("ohne-mappe/Kaputt.notiz/notiz.yaml", "kennung: \(kaputt)\ntitel: [kaputt\n")
        try u.schreibe("ohne-mappe/Haengt.notiz/notiz.yaml",
                       "kennung: \(haengt)\ntitel: Hängt\ntext: x\nsiehe:\n- kennung: \(kaputt)\n")
        try u.schreibe("ohne-mappe/Ref.notiz/notiz.yaml",
                       "kennung: \(aufGeaendertes)\ntitel: Ref\ntext: x\nsiehe:\n- kennung: \(K.notiz3)\n")
        try u.schreibe("ohne-mappe/Leer.notiz/notiz.yaml",
                       "kennung: \(insLeere)\ntitel: Leer\ntext: x\nsiehe:\n- kennung: \(unbekannt)\n")
        try u.schreibe(Self.dritte, "kennung: \(K.notiz3)\ntitel: [kaputt\n")

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [kaputt: "abgelehnt", haengt: "abgelehnt", aufGeaendertes: "herein.neu",
                                         insLeere: "abgelehnt", K.notiz3: "abgelehnt"])
        let folge = try #require(u.zeile(haengt, in: plan))
        #expect(folge.istFolgeAblehnung)
        #expect(folge.folgeVon == [OrdnerKennung(kaputt)])
        #expect(grund(u, haengt, in: plan)?.contains("hängt am abgelehnten Objekt") == true)
        #expect(u.zeile(kaputt, in: plan)?.istFolgeAblehnung == false)
        #expect(u.zeile(insLeere, in: plan)?.istFolgeAblehnung == false)
        #expect(grund(u, insLeere, in: plan)
            == "siehe: verweist auf \(unbekannt), das es weder im Ordner noch in der App gibt.")
    }

    @Test("Alle eigenständigen Gründe zugleich: Verweisprüfung des Kits und Vorprüfung der App",
          arguments: AblageArt.allCases)
    func alleGruende(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        u.domaene.gesperrteMappen = [K.mappeB]
        let neu = K.k(31)
        try u.schreibe("mappen/Beta/Neu.notiz/notiz.yaml",
                       "kennung: \(neu)\ntitel: Neu\ntext: x\nsiehe:\n- kennung: \(K.k(99))\n")

        let plan = try await u.plane()
        let grund = try #require(grund(u, neu, in: plan))
        #expect(grund.contains("weder im Ordner noch in der App"))
        #expect(grund.contains("„Beta“ ist gesperrt"))
        // Anwenden rechnet dasselbe: kein „Plan veraltet“.
        try await u.wendeAn(plan)
    }

    // MARK: Befund 3 — verwaiste Dateien

    @Test("Eine Datei, die ein Objekt noch nennt, gilt nicht als „gehört zu keinem Objekt“",
          arguments: AblageArt.allCases)
    func nichtVerwaist(art: AblageArt) async throws {
        var zustand = K.beispiel
        let bild = Data("geteiltes Bild".utf8)
        zustand.notizen[K.notiz3]?.bilder = [bild]
        let u = try await umgebung(art, zustand)
        defer { u.aufraeumen() }
        try u.ersetze(Self.dritte, "titel: Dritte", "titel: [kaputt")
        try u.schreibe("bilder/fremd.bin", "fremd")

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz3: "abgelehnt"])
        #expect(plan.nichtZugeordnet == ["bilder/fremd.bin"])
    }

    // MARK: Befund 4 — Stand nach Folgeänderungen

    @Test("Einlesen ändert in der App ein anderes Objekt mit: Der Stand trägt dessen neue Fassung",
          arguments: AblageArt.allCases)
    func standNachFolgeaenderung(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        // „Erste“ verweist auf „Zweite“ und schreibt deren Titel als Lesehilfe.
        try u.ersetze(Self.zweite + "/notiz.yaml", "titel: Zweite", "titel: Zweite neu")
        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz2: "herein.geaendert"])
        try await u.wendeAn(plan)
        #expect(u.text(Self.erste)?.contains("Zweite neu") == true)
        #expect(try await u.plane().alleUnveraendert)

        try u.ersetze(Self.erste, "text: Eins", "text: Eins außen")
        #expect(u.abweichungen(try await u.plane()) == [K.notiz1: "herein.geaendert"])
    }
}
