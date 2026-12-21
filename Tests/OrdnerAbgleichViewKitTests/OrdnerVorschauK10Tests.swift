//
//  OrdnerVorschauK10Tests.swift
//  OrdnerAbgleichViewKitTests
//
//  Befunde der ersten Simulatorprüfung beim Abnehmer (Vorhaben `2026-12-kit-kern`, K10):
//  Folge-Ablehnungen als eigene Untergruppe, Einzahl/Mehrzahl, Einstieg ohne
//  überholte Meldung.
//

import Foundation
import Testing
@testable import OrdnerAbgleichCoreKit
@testable import OrdnerAbgleichViewKit
@testable import OrdnerAbgleichTestHilfen

@Suite("Befunde K10 in der Vorschau")
@MainActor
struct OrdnerVorschauK10Tests {

    @Test("Folge-Ablehnungen: ursächliche zuerst, Folgen als eigene, eingeklappte Untergruppe mit Zähler")
    func folgeUntergruppe() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        try await u.schreibe()
        let kaputt = K.k(31), folge1 = K.k(32), folge2 = K.k(33)
        u.schreibe("ohne-mappe/Kaputt.notiz/notiz.yaml", "kennung: \(kaputt)\ntitel: [kaputt\n")
        for (kennung, titel) in [(folge1, "Folge1"), (folge2, "Folge2")] {
            u.schreibe("ohne-mappe/\(titel).notiz/notiz.yaml",
                       "kennung: \(kennung)\ntitel: \(titel)\ntext: x\nsiehe:\n- kennung: \(kaputt)\n")
        }
        let v = try await u.vorschau()
        #expect(v.ursaechlicheAblehnungen.map(\.kennung) == [OrdnerKennung(kaputt)])
        #expect(Set(v.folgeAblehnungen.map(\.kennung)) == [OrdnerKennung(folge1), OrdnerKennung(folge2)])
        #expect(v.zeilen(in: .abgelehnt).first?.kennung == OrdnerKennung(kaputt))
        #expect(v.zaehlerText(.abgelehnt) == "1 + 2 als Folge")
        #expect(v.folgeTitel == "Als Folge abgelehnt (2)")
        #expect(!v.folgeListeOffen)
        let folge = try #require(v.folgeAblehnungen.first)
        #expect(v.detailHinweise(folge).contains { $0.hasPrefix("Nur als Folge abgelehnt — hängt an Notiz") })
    }

    @Test("Einzahl und Mehrzahl in zusammengesetzten Zähl-Texten")
    func einzahlMehrzahl() throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        func vorschau(inhalte: Int) -> (OrdnerAbgleichVorschauViewModel, OrdnerPlanZeile) {
            let zeile = OrdnerPlanZeile(kennung: OrdnerKennung(K.mappeA), art: TestArt.mappe, titel: "Alpha",
                                        einordnung: .aussenGeloescht(appGeaendert: false),
                                        inhalte: (0..<inhalte).map { OrdnerKennung(K.k(40 + $0)) })
            let plan = OrdnerAbgleichPlan(zeilen: [zeile], nichtZugeordnet: inhalte == 1 ? ["a.bin"] : ["a.bin", "b.bin"],
                                          arten: [TestArt.mappe: u.domaene.darstellung(TestArt.mappe)])
            return (OrdnerAbgleichVorschauViewModel(plan: plan, anbindung: u.viewModel.anbindung) { _, _ in }, zeile)
        }
        let (eins, zeileEins) = vorschau(inhalte: 1)
        #expect(eins.loeschHinweise(zeileEins).contains("Enthält 1 Objekt, das nicht zum Löschen entschieden ist."))
        #expect(eins.hinweise.contains { $0.hasPrefix("1 Datei im Ordner gehört zu keinem Objekt und bleibt liegen") })
        let (zwei, zeileZwei) = vorschau(inhalte: 2)
        #expect(zwei.loeschHinweise(zeileZwei).contains("Enthält 2 Objekte, die nicht zum Löschen entschieden sind."))
        #expect(zwei.hinweise.contains { $0.hasPrefix("2 Dateien im Ordner gehören zu keinem Objekt und bleiben liegen") })
    }

    @Test("Einstieg: Beim Erscheinen entfällt die überholte Meldung „stimmen überein“, der Stand wird neu gelesen")
    func erscheintVerwirftMeldung() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        try await u.schreibe()
        await u.viewModel.starteAbgleich()
        #expect(u.viewModel.abgleichMeldung?.contains("stimmen überein") == true)
        #expect(u.viewModel.abgleichMeldungZeitpunkt != nil)

        u.domaene.zustand.notizen[K.notiz3]?.text = "Drei geändert"
        u.viewModel.erscheint()
        #expect(u.viewModel.abgleichMeldung == nil)
        if case .geladen = u.viewModel.standStatus {} else { Issue.record("Stand fehlt") }

        let v = try await u.vorschau()
        #expect(v.gruppen == [.hinaus])
    }
}
