//
//  OrdnerFolgewirkungK11Tests.swift
//  OrdnerAbgleichCoreKitTests
//
//  Folgewirkungen des Einlesens (Vorhaben `2026-12-kit-kern`, K11; Referenz R15): Was sich
//  in der App erst DURCH das Anwenden ändert, steht nach demselben Lauf im Ordner, sofern
//  dessen Fassung dem Stand entspricht — für alle Objekte, nicht nur für die Zeilen des
//  Plans. Außen Geändertes, das nicht eingelesen wurde, bleibt unangetastet. Jeweils gegen
//  einen temporären Ordner und die Speicher-Ablage.
//

import Foundation
import Testing
@testable import OrdnerAbgleichCoreKit
@testable import OrdnerAbgleichTestHilfen

@Suite("Folgewirkungen K11: frisches Abbild nach dem Anwenden")
@MainActor
struct OrdnerFolgewirkungK11Tests {

    static let notiz4 = K.k(14)
    static let erste = "mappen/Alpha/Erste.notiz/notiz.yaml"
    static let zweite = "mappen/Alpha/Zweite.notiz"
    static let dritte = "ohne-mappe/Dritte.notiz/notiz.yaml"
    static let vierte = "mappen/Beta/Vierte.notiz/notiz.yaml"

    /// Beispiel, in dem drei Notizen an verschiedenen Stellen auf „Zweite“ verweisen:
    /// „Erste“ (Alpha, mit Anhängen), „Dritte“ (ohne Mappe) und „Vierte“ (Beta, dazu auf „Erste“).
    static var zustand: TestZustand {
        var z = K.beispiel
        z.notizen[K.notiz3]?.siehe = [K.notiz2]
        z.notizen[notiz4] = TestNotiz(titel: "Vierte", text: "Vier", mappe: K.mappeB, siehe: [K.notiz1, K.notiz2])
        return z
    }

    private func umgebung(_ art: AblageArt) async throws -> TestUmgebung {
        let u = try TestUmgebung(art, Self.zustand)
        try await u.schreibe()
        #expect(try await u.plane().alleUnveraendert)
        u.domaene.loeschenEntferntVerweise = true
        return u
    }

    @Test("Ziel außen gelöscht, Verweisende lesbar, „In der App löschen“: alle Verweisenden im selben Lauf neu, Stand trägt sie",
          arguments: AblageArt.allCases)
    func lesbareVerweisendeNeu(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        try u.entferne(Self.zweite)

        let plan = try await u.plane()
        // Lesbar (keine strengen Verweise): nur die Löschung ist offen, nichts abgelehnt.
        #expect(u.abweichungen(plan) == [K.notiz2: "aussenGeloescht"])

        try await u.wendeAn(plan, entscheidungen: OrdnerEntscheidungen([OrdnerKennung(K.notiz2): .inAppLoeschen]))
        #expect(u.domaene.zustand.notizen[K.notiz2] == nil)
        for pfad in [Self.erste, Self.dritte, Self.vierte] {
            let text = try #require(u.text(pfad), "\(pfad) fehlt")
            #expect(!text.contains(K.notiz2), "\(pfad) nennt die gelöschte Notiz noch")
        }
        #expect(u.text(Self.vierte)?.contains(K.notiz1) == true)
        #expect(try await u.plane().alleUnveraendert)

        // Der Stand trägt die neuen Fassungen: außen geändert ist „herein“, kein Konflikt.
        try u.ersetze(Self.dritte, "text: Drei", "text: Drei außen")
        try u.ersetze(Self.vierte, "text: Vier", "text: Vier außen")
        #expect(u.abweichungen(try await u.plane()) == [K.notiz3: "herein.geaendert", Self.notiz4: "herein.geaendert"])
    }

    @Test("Ein Verweisender ist außen geändert und abgewählt: Er bleibt unangetastet, die übrigen werden neu geschrieben",
          arguments: AblageArt.allCases)
    func abgewaehlterVerweisenderUnangetastet(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        try u.entferne(Self.zweite)
        try u.ersetze(Self.dritte, "text: Drei", "text: Drei außen")
        let vorher = try #require(u.daten(Self.dritte))

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz2: "aussenGeloescht", K.notiz3: "herein.geaendert"])
        try await u.wendeAn(plan, auswahl: [],
                            entscheidungen: OrdnerEntscheidungen([OrdnerKennung(K.notiz2): .inAppLoeschen]))

        #expect(u.daten(Self.dritte) == vorher, "abgewählte Ordnerfassung wurde überschrieben")
        #expect(u.text(Self.erste)?.contains(K.notiz2) == false)
        #expect(u.text(Self.vierte)?.contains(K.notiz2) == false)
        // Offen bleibt nur die abgewählte Zeile — sie verweist jetzt ins Leere (abgelehnt).
        let danach = try await u.plane()
        #expect(Set(u.abweichungen(danach).keys) == [K.notiz3])
    }

    @Test("Außen geänderter Verweisender zeigt auf ein Ziel, das im selben Lauf gelöscht wird: übersprungen, unangetastet, die übrigen neu",
          arguments: AblageArt.allCases)
    func ausgewaehlterVerweisAufGeloeschtes(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        try u.entferne(Self.zweite)
        try u.ersetze(Self.dritte, "text: Drei", "text: Drei außen")
        let vorher = try #require(u.daten(Self.dritte))

        let plan = try await u.plane()
        let entscheidungen = OrdnerEntscheidungen([OrdnerKennung(K.notiz2): .inAppLoeschen])
        // R17: Die Vorschau zeigt schon, dass die Zeile bei dieser Entscheidung nicht übernommen wird.
        let vorhersage = try #require(plan.nichtUebernommen(auswahl: plan.standardAuswahl, entscheidungen: entscheidungen)[OrdnerKennung(K.notiz3)])
        let ergebnis = try await u.wendeAn(plan, entscheidungen: entscheidungen)
        // R9/R16: Ein harter Verweis auf Gelöschtes — die Ordnerfassung kann so nicht herein;
        // sie bleibt mit Grund übersprungen und unangetastet (R2).
        let uebersprungen = try #require(ergebnis.eingelesen.uebersprungen.first { $0.kennung == OrdnerKennung(K.notiz3) })
        #expect(uebersprungen.grund == vorhersage.grund)
        #expect(uebersprungen.grund.contains("solange Notiz „Zweite“ in der App gelöscht wird"))
        #expect(u.domaene.zustand.notizen[K.notiz2] == nil)
        #expect(u.domaene.zustand.notizen[K.notiz3]?.text == "Drei")
        #expect(u.daten(Self.dritte) == vorher)
        #expect(u.text(Self.erste)?.contains(K.notiz2) == false)
        #expect(u.text(Self.vierte)?.contains(K.notiz2) == false)
        // Danach offen nur sie — abgelehnt mit Verweis ins Leere, bis außen korrigiert.
        let danach = try await u.plane()
        #expect(Set(u.abweichungen(danach).keys) == [K.notiz3])
        try u.ersetze(Self.dritte, "- kennung: \(K.notiz2)\n  titel: Zweite\n", "")
        // Die App hat den Verweis als Folgewirkung schon entfernt (Stand alt), der Ordner
        // ändert anders — ein Konflikt, „Ordner übernehmen“ löst ihn.
        let korrigiert = try await u.plane()
        #expect(u.abweichungen(korrigiert) == [K.notiz3: "konflikt"])
        try await u.wendeAn(korrigiert, entscheidungen: OrdnerEntscheidungen([OrdnerKennung(K.notiz3): .ordnerUebernehmen]))
        #expect(u.domaene.zustand.notizen[K.notiz3]?.text == "Drei außen")
        #expect(try await u.plane().alleUnveraendert)
    }

    // MARK: Beidseitig weg — Dateien außerhalb des Objektordners (R16)

    static let bildEigen = Data("nur Zweite".utf8)
    static let bildGeteilt = Data("Zweite und Dritte".utf8)
    static let bildErste = Data("nur Erste".utf8)

    private func imPapierkorb(_ u: TestUmgebung, _ pfad: String) throws -> Bool {
        try u.pfade().contains { $0.hasPrefix(".papierkorb/") && $0.hasSuffix("/" + pfad) }
    }

    @Test("„In der App löschen“: ein nur vom Gelöschten genanntes Bild wandert in den Papierkorb, ein geteiltes bleibt",
          arguments: AblageArt.allCases)
    func bildDesGeloeschten(art: AblageArt) async throws {
        var z = Self.zustand
        z.notizen[K.notiz2]?.bilder = [Self.bildEigen, Self.bildGeteilt]
        z.notizen[K.notiz3]?.bilder = [Self.bildGeteilt]
        let u = try TestUmgebung(art, z)
        defer { u.aufraeumen() }
        try await u.schreibe()
        #expect(try await u.plane().alleUnveraendert)
        u.domaene.loeschenEntferntVerweise = true
        try u.entferne(Self.zweite)

        let plan = try await u.plane()
        try await u.wendeAn(plan, entscheidungen: OrdnerEntscheidungen([OrdnerKennung(K.notiz2): .inAppLoeschen]))
        #expect(u.daten(TestBild.pfad(Self.bildEigen)) == nil)
        #expect(try imPapierkorb(u, TestBild.pfad(Self.bildEigen)))
        #expect(u.daten(TestBild.pfad(Self.bildGeteilt)) == Self.bildGeteilt)
        let danach = try await u.plane()
        #expect(danach.alleUnveraendert)
        #expect(danach.nichtZugeordnet.isEmpty)
    }

    @Test("Mappe außen gelöscht, nur sie entschieden, die App löscht ihre Notizen mit: Ordner danach = Abbild, Plan leer",
          arguments: AblageArt.allCases)
    func cascadeOhneEigeneEntscheidung(art: AblageArt) async throws {
        var z = Self.zustand
        z.notizen[K.notiz1]?.bilder = [Self.bildErste]
        let u = try TestUmgebung(art, z)
        defer { u.aufraeumen() }
        try await u.schreibe()
        #expect(try await u.plane().alleUnveraendert)
        u.domaene.loeschenEntferntVerweise = true
        u.domaene.loeschenMitInhalt = true
        try u.entferne("mappen/Alpha")

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.mappeA: "aussenGeloescht", K.notiz1: "aussenGeloescht",
                                         K.notiz2: "aussenGeloescht"])
        try await u.wendeAn(plan, entscheidungen: OrdnerEntscheidungen([OrdnerKennung(K.mappeA): .inAppLoeschen]))
        #expect(u.domaene.zustand.mappen[K.mappeA] == nil)
        #expect(u.domaene.zustand.notizen[K.notiz1] == nil)
        #expect(u.domaene.zustand.notizen[K.notiz2] == nil)
        // Folgewirkung bei den Verweisenden, Bild der mitgelöschten Notiz im Papierkorb.
        for pfad in [Self.dritte, Self.vierte] {
            let text = try #require(u.text(pfad))
            #expect(!text.contains(K.notiz1) && !text.contains(K.notiz2), "\(pfad) nennt Gelöschtes")
        }
        #expect(u.daten(TestBild.pfad(Self.bildErste)) == nil)
        #expect(try imPapierkorb(u, TestBild.pfad(Self.bildErste)))
        let danach = try await u.plane()
        #expect(danach.alleUnveraendert)
        #expect(danach.nichtZugeordnet.isEmpty)
        // Ordner = Abbild der App.
        let abbild = try await u.domaene.abbild()
        for (pfad, inhalt) in abbild.dateien {
            #expect(u.daten(pfad).map(OrdnerHash.hex) == inhalt.hash, "\(pfad) weicht vom Abbild ab")
        }
    }

    @Test("Titel außen geändert: Lesehilfen der Verweisenden (nur „alles“) stehen im selben Lauf aktuell im Ordner",
          arguments: AblageArt.allCases)
    func lesehilfenAktuell(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        try u.ersetze(Self.zweite + "/notiz.yaml", "titel: Zweite", "titel: Zweite neu")

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz2: "herein.geaendert"])
        try await u.wendeAn(plan)
        #expect(u.domaene.zustand.notizen[K.notiz2]?.titel == "Zweite neu")
        for pfad in [Self.erste, Self.dritte, Self.vierte] {
            let text = try #require(u.text(pfad), "\(pfad) fehlt")
            #expect(text.contains("titel: Zweite neu"), "\(pfad) trägt die alte Lesehilfe")
        }
        #expect(try await u.plane().alleUnveraendert)
    }
}
