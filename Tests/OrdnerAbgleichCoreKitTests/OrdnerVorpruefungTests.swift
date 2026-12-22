//
//  OrdnerVorpruefungTests.swift
//  OrdnerAbgleichCoreKitTests
//
//  Vorprüfung gegen den Bestand beim Planen (Referenz R13) — Vorhaben
//  `2026-12-kit-kern`, K9. Regeln der Testdomäne: Notizen dürfen nicht in eine
//  gesperrte Mappe; eine Mappe mit Notizen darf nicht gelöscht werden. Jeweils gegen
//  einen temporären Ordner und die Speicher-Ablage.
//

import Foundation
import Testing
import OrdnerAbgleichCoreKit
@testable import OrdnerAbgleichTestHilfen

@Suite("Vorprüfung gegen den Bestand")
@MainActor
struct OrdnerVorpruefungTests {

    static let neuGesperrt = K.k(31), neuVerweist = K.k(32), neuFrei = K.k(33)
    static let dritte = "ohne-mappe/Dritte.notiz"

    private func umgebung(_ art: AblageArt) async throws -> TestUmgebung {
        let u = try TestUmgebung(art)
        try await u.schreibe()
        #expect(try await u.plane().alleUnveraendert)
        return u
    }

    private func notiz(_ kennung: String, _ titel: String, siehe: String? = nil) -> String {
        var text = "kennung: \(kennung)\ntitel: \(titel)\ntext: Hallo\n"
        if let siehe { text += "siehe:\n- kennung: \(siehe)\n" }
        return text
    }

    private func grund(_ u: TestUmgebung, _ kennung: String, in plan: OrdnerAbgleichPlan) -> String? {
        if case .abgelehnt(let grund) = u.einordnung(kennung, in: plan) { return grund }
        return nil
    }

    // MARK: herein

    @Test("Neu in gesperrter Mappe: Vorschau „abgelehnt“ mit Grund, Abhängiges fällt mit, der Rest wird übernommen",
          arguments: AblageArt.allCases)
    func neuInGesperrterMappe(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        u.domaene.gesperrteMappen = [K.mappeB]
        try u.schreibe("mappen/Beta/Gesperrt.notiz/notiz.yaml", notiz(Self.neuGesperrt, "Gesperrt"))
        try u.schreibe("ohne-mappe/Verweist.notiz/notiz.yaml", notiz(Self.neuVerweist, "Verweist", siehe: Self.neuGesperrt))
        try u.schreibe("ohne-mappe/Frei.notiz/notiz.yaml", notiz(Self.neuFrei, "Frei"))

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [Self.neuGesperrt: "abgelehnt", Self.neuVerweist: "abgelehnt",
                                         Self.neuFrei: "herein.neu"])
        #expect(grund(u, Self.neuGesperrt, in: plan) == "Die Mappe „Beta“ ist gesperrt; Notizen dürfen nicht hinein.")
        #expect(grund(u, Self.neuVerweist, in: plan)?.hasPrefix("siehe:") == true)
        #expect(plan.standardAuswahl == [OrdnerKennung(Self.neuFrei)])

        let vorher = u.domaene.zustand
        let ergebnis = try await u.wendeAn(plan)
        #expect(ergebnis.abgelehnt == 2)
        #expect(ergebnis.eingelesen.uebersprungen.isEmpty)
        var erwartet = vorher
        erwartet.notizen[Self.neuFrei] = TestNotiz(titel: "Frei", text: "Hallo", mappe: nil)
        #expect(u.domaene.zustand == erwartet)
        // Unangetastet auch im Ordner.
        #expect(u.text("mappen/Beta/Gesperrt.notiz/notiz.yaml") != nil)

        let danach = try await u.plane()
        #expect(u.abweichungen(danach) == [Self.neuGesperrt: "abgelehnt", Self.neuVerweist: "abgelehnt"])
        #expect(grund(u, Self.neuGesperrt, in: danach) == grund(u, Self.neuGesperrt, in: plan))
    }

    @Test("Verschoben in gesperrte Mappe: abgelehnt, Bestand unverändert; Ändern am Platz bleibt erlaubt",
          arguments: AblageArt.allCases)
    func verschobenInGesperrteMappe(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        u.domaene.gesperrteMappen = [K.mappeA, K.mappeB]
        try u.verschiebe(Self.dritte, "mappen/Beta/Dritte.notiz")
        try u.ersetze("mappen/Alpha/Erste.notiz/notiz.yaml", "text: Eins", "text: Eins außen")

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz3: "abgelehnt", K.notiz1: "herein.geaendert"])
        #expect(grund(u, K.notiz3, in: plan)?.contains("„Beta“ ist gesperrt") == true)

        try await u.wendeAn(plan)
        #expect(u.domaene.zustand.notizen[K.notiz3]?.mappe == nil)
        #expect(u.domaene.zustand.notizen[K.notiz1]?.text == "Eins außen")
        #expect(u.abweichungen(try await u.plane()) == [K.notiz3: "abgelehnt"])
    }

    // MARK: Konflikt und Löschung

    @Test("Konflikt: „Ordner übernehmen“ gesperrt mit Grund, „App behalten“ bleibt", arguments: AblageArt.allCases)
    func konflikt(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        u.domaene.gesperrteMappen = [K.mappeB]
        try u.verschiebe(Self.dritte, "mappen/Beta/Dritte.notiz")
        u.domaene.zustand.notizen[K.notiz3]?.text = "Drei in der App"

        var plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz3: "konflikt"])
        let zeile = try #require(u.zeile(K.notiz3, in: plan))
        #expect(zeile.sperrGrund == "Die Mappe „Beta“ ist gesperrt; Notizen dürfen nicht hinein.")
        #expect(OrdnerEntscheidung.gesperrte(fuer: zeile) == .ordnerUebernehmen)
        #expect(OrdnerEntscheidung.moeglich(fuer: zeile, in: plan) == [.appBehalten])

        // „Ordner übernehmen“ wird übergangen: Die Zeile bleibt offen.
        let uebergangen = try await u.wendeAn(plan, entscheidungen: OrdnerEntscheidungen([OrdnerKennung(K.notiz3): .ordnerUebernehmen]))
        #expect(uebergangen.konflikteEntschieden == 0)
        #expect(uebergangen.offeneKonflikte == 1)
        #expect(u.domaene.zustand.notizen[K.notiz3] == TestNotiz(titel: "Dritte", text: "Drei in der App", mappe: nil))

        plan = try await u.plane()
        #expect(u.zeile(K.notiz3, in: plan)?.sperrGrund != nil)
        let behalten = try await u.wendeAn(plan, entscheidungen: OrdnerEntscheidungen([OrdnerKennung(K.notiz3): .appBehalten]))
        #expect(behalten.konflikteEntschieden == 1)
        #expect(u.text(Self.dritte + "/notiz.yaml")?.contains("Drei in der App") == true)
        let danach = try await u.plane()
        #expect(danach.alleUnveraendert, "\(u.abweichungen(danach))")
    }

    @Test("Außen gelöscht: „In der App löschen“ gesperrt für eine Mappe mit Notizen", arguments: AblageArt.allCases)
    func aussenGeloescht(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        u.domaene.mappenMitNotizenSchuetzen = true
        try u.entferne("mappen/Alpha")

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.mappeA: "aussenGeloescht", K.notiz1: "aussenGeloescht",
                                         K.notiz2: "aussenGeloescht"])
        let mappe = try #require(u.zeile(K.mappeA, in: plan))
        #expect(mappe.sperrGrund == "Die Mappe enthält in der App noch 2 Notiz(en).")
        #expect(OrdnerEntscheidung.moeglich(fuer: mappe, in: plan) == [.wiederHinausschreiben])
        let notiz = try #require(u.zeile(K.notiz1, in: plan))
        #expect(notiz.sperrGrund == nil)
        #expect(OrdnerEntscheidung.moeglich(fuer: notiz, in: plan) == [.inAppLoeschen, .wiederHinausschreiben])

        let ergebnis = try await u.wendeAn(plan, entscheidungen: OrdnerEntscheidungen([
            OrdnerKennung(K.mappeA): .inAppLoeschen, OrdnerKennung(K.notiz1): .inAppLoeschen,
        ]))
        #expect(ergebnis.eingelesen.geloescht == [OrdnerKennung(K.notiz1)])
        #expect(u.domaene.zustand.mappen[K.mappeA] != nil)
        #expect(u.domaene.zustand.notizen[K.notiz1] == nil)
        #expect(u.domaene.zustand.notizen[K.notiz2] != nil)
    }

    // MARK: Plan veraltet und Standard

    @Test("Ändert sich das Urteil der Vorprüfung seit der Vorschau, ist der Plan veraltet", arguments: AblageArt.allCases)
    func planVeraltet(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        try u.schreibe("mappen/Beta/Gesperrt.notiz/notiz.yaml", notiz(Self.neuGesperrt, "Gesperrt"))
        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [Self.neuGesperrt: "herein.neu"])

        u.domaene.gesperrteMappen = [K.mappeB]
        let vorher = u.domaene.zustand
        await #expect(throws: OrdnerAbgleichFehler.planVeraltet) { try await u.wendeAn(plan) }
        #expect(u.domaene.zustand == vorher)

        // Umgekehrt: Die Sperre fällt weg.
        let gesperrt = try await u.plane()
        #expect(u.abweichungen(gesperrt) == [Self.neuGesperrt: "abgelehnt"])
        u.domaene.gesperrteMappen = []
        await #expect(throws: OrdnerAbgleichFehler.planVeraltet) { try await u.wendeAn(gesperrt) }
    }

    @Test("Standard-Implementierung lehnt nichts ab")
    func standard() async throws {
        let innen = TestDomaene(K.beispiel)
        innen.gesperrteMappen = [K.mappeB]
        let domaene = OhneVorpruefung(innen)
        let ablage = OrdnerSpeicherAblage(name: "standard")
        let verzeichnis = FileManager.default.temporaryDirectory
            .appending(path: "OrdnerAbgleichKitTest-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: verzeichnis) }
        let engine = OrdnerAbgleichEngine(domaene: domaene, standStore: OrdnerAbgleichStandStore(verzeichnis: verzeichnis))
        _ = try await engine.schreibe(in: ablage)
        ablage["mappen/Beta/Gesperrt.notiz/notiz.yaml"] = Data(notiz(Self.neuGesperrt, "Gesperrt").utf8)

        let plan = try await engine.plane(in: ablage)
        #expect(plan.zeile(OrdnerKennung(Self.neuGesperrt))?.einordnung == .herein(.neu))
        #expect(plan.zeilen.allSatisfy { $0.sperrGrund == nil })
        _ = try await engine.wendeAn(plan: plan, auswahl: plan.standardAuswahl, in: ablage)
        #expect(innen.zustand.notizen[Self.neuGesperrt]?.mappe == K.mappeB)
    }
}

extension OrdnerVorpruefungTests {

    @Test("K12: Vorprüfung mit Ursache — die Zeile steht als Folge-Ablehnung, die Ursache nicht",
          arguments: AblageArt.allCases)
    func vorabFolge(art: AblageArt) async throws {
        let u = try await umgebung(art)
        defer { u.aufraeumen() }
        u.domaene.gesperrteMappen = [K.mappeB]
        u.domaene.vorabFolgen = [Self.neuFrei: ("Hängt an „Gesperrt“.", Self.neuGesperrt)]
        try u.schreibe("mappen/Beta/Gesperrt.notiz/notiz.yaml", notiz(Self.neuGesperrt, "Gesperrt"))
        try u.schreibe("ohne-mappe/Frei.notiz/notiz.yaml", notiz(Self.neuFrei, "Frei"))

        let plan = try await u.plane()
        let ursache = try #require(plan.zeile(OrdnerKennung(Self.neuGesperrt)))
        let folge = try #require(plan.zeile(OrdnerKennung(Self.neuFrei)))
        #expect(!ursache.istFolgeAblehnung)
        #expect(folge.istFolgeAblehnung)
        #expect(folge.folgeVon == [OrdnerKennung(Self.neuGesperrt)])
        #expect(plan.standardAuswahl.isEmpty)
    }

    @Test("K12: Dativ der Mehrzahl („in 18 Tagen“, „2 Einträgen“, „3 Fotos“)")
    func dativ() {
        #expect(OrdnerArtDarstellung.dativ("Tage") == "Tagen")
        #expect(OrdnerArtDarstellung.dativ("Einträge") == "Einträgen")
        #expect(OrdnerArtDarstellung.dativ("Routinen") == "Routinen")
        #expect(OrdnerArtDarstellung.dativ("Fotos") == "Fotos")
        #expect(OrdnerArtDarstellung.dativ("Ziele") == "Zielen")
        let eigen = OrdnerArtDarstellung(bezeichnung: "Stichwort", mehrzahl: "Stichwörter", symbol: "tag", rang: 1,
                                         mehrzahlDativ: "Stichwörtern")
        #expect(eigen.mehrzahlDativ == "Stichwörtern")
    }
}

/// Reicht alles an die Testdomäne durch — außer `pruefeVorab`: Hier greift die
/// Standard-Implementierung des Protokolls.
@MainActor
private final class OhneVorpruefung: OrdnerAbgleichDomaene {
    typealias Dokument = TestDokument
    nonisolated let innen: TestDomaene
    nonisolated let konfiguration: OrdnerAbgleichKonfiguration

    init(_ innen: TestDomaene) {
        self.innen = innen
        konfiguration = innen.konfiguration
    }

    nonisolated func darstellung(_ art: OrdnerArt) -> OrdnerArtDarstellung { innen.darstellung(art) }
    func abbild() async throws -> OrdnerAbbild { try await innen.abbild() }
    nonisolated func lies(_ dateien: [String: OrdnerDateiInhalt], seite: OrdnerSeite) throws -> OrdnerLesung<TestDokument> {
        try innen.lies(dateien, seite: seite)
    }
    nonisolated func kanon(_ objekt: OrdnerObjekt<TestDokument>, umfang: OrdnerKanonUmfang) -> OrdnerKanon {
        innen.kanon(objekt, umfang: umfang)
    }
    nonisolated func verweise(_ objekt: OrdnerObjekt<TestDokument>) -> [OrdnerVerweisAngabe] { innen.verweise(objekt) }
    func wendeAn(_ auftrag: OrdnerEinleseAuftrag<TestDokument>) async throws -> OrdnerEinleseBericht {
        try await innen.wendeAn(auftrag)
    }
}
