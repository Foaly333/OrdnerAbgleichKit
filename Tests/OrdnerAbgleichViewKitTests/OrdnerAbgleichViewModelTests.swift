//
//  OrdnerAbgleichViewModelTests.swift
//  OrdnerAbgleichViewKitTests
//
//  Einstiegsansicht: Ordner (gemerkt, fest, Ablage), Stand, „In Ordner schreiben“,
//  „Abgleichen…“, „Neu beginnen…“, „Ordner vergessen“, Fehlerpfade.
//

import Foundation
import Testing
@testable import OrdnerAbgleichCoreKit
@testable import OrdnerAbgleichViewKit
@testable import OrdnerAbgleichTestHilfen

@Suite("Einstieg")
@MainActor
struct OrdnerAbgleichViewModelTests {

    @Test("Ablage: erreichbar, ohne Dateiauswahl, noch kein Stand; Schreiben legt den Stand an")
    func schreibenUndStand() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        let vm = u.viewModel
        #expect(!vm.ordnerIstWaehlbar)
        #expect(vm.ordnerPfad != nil)
        #expect(vm.standStatus == .keiner)
        #expect(vm.kannSchreiben && vm.kannAbgleichen && !vm.kannNeuBeginnen)
        #expect(vm.statusZeile == "Noch kein Abgleich")

        try await u.schreibe()
        let ergebnis = try #require(vm.letztesErgebnis)
        #expect(ergebnis.geschrieben.contains(ViewKitUmgebung.n1))
        #expect(!vm.laeuft && vm.fortschritt == nil)
        if case .geladen = vm.standStatus {} else { Issue.record("Stand fehlt: \(String(describing: vm.standStatus))") }
        #expect(vm.kannNeuBeginnen)
        #expect(vm.statusZeile.hasPrefix("Letzter Lauf: "))
        #expect(vm.letzterLaufText != nil)
    }

    @Test("Nichts abzugleichen: keine Vorschau, sondern eine Meldung")
    func nichtsAbzugleichen() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        try await u.schreibe()
        await u.viewModel.starteAbgleich()
        #expect(u.viewModel.vorschau == nil)
        #expect(u.viewModel.abgleichMeldung?.contains("nichts abzugleichen") == true)
        #expect(u.viewModel.abgleichMeldung?.contains("7 Objekte") == true)
    }

    @Test("Abgleichen öffnet die Vorschau; solange sie offen ist, kein zweiter Start und kein Neubeginn")
    func vorschauOffen() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        try await u.schreibe()
        try u.ersetze(ViewKitUmgebung.n1, "text: Eins", "text: Eins!")
        let vorschau = try await u.vorschau()
        #expect(!u.viewModel.kannAbgleichen)
        #expect(!u.viewModel.kannNeuBeginnen)
        #expect(vorschau.gruppen == [.hereinGeaendert])
        u.viewModel.schliesseVorschau()
        #expect(u.viewModel.vorschau == nil)
        #expect(u.domaene.zustand.notizen[K.notiz1]?.text == "Eins", "Schließen wendet nichts an")
    }

    @Test("Anwenden schließt die Vorschau und zeigt das Ergebnis; Stand fortgeschrieben")
    func anwendenErgebnis() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        try await u.schreibe()
        try u.ersetze(ViewKitUmgebung.n1, "text: Eins", "text: Eins!")
        u.entferne(ViewKitUmgebung.n3)
        let vorschau = try await u.vorschau()
        await vorschau.wendeAn()
        #expect(u.viewModel.vorschau == nil)
        let ergebnis = try #require(u.viewModel.letztesAnwendeErgebnis)
        #expect(ergebnis.eingelesen.geaendert == [OrdnerKennung(K.notiz1)])
        #expect(u.viewModel.letztesErgebnis == nil)
        #expect(u.viewModel.offenGebliebenText == "1 Löschung — unangetastet geblieben.")
        #expect(u.domaene.zustand.notizen[K.notiz1]?.text == "Eins!")
        #expect(u.domaene.zustand.notizen[K.notiz3] != nil, "ohne Entscheidung unangetastet")
    }

    @Test("Neu beginnen verwirft den Stand; danach ist er „keiner“")
    func neuBeginnen() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        try await u.schreibe()
        u.viewModel.beginneNeu()
        #expect(u.viewModel.standStatus == .keiner)
        #expect(u.viewModel.fehlermeldung == nil)
        #expect(!u.viewModel.kannNeuBeginnen)
    }

    @Test("Zu neue Formatversion: deutsche Fehlermeldung aus dem CoreKit, keine Vorschau")
    func fehlerFormatversion() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        try await u.schreibe()
        u.schreibe("ordner.yaml", "formatVersion: 9\n")
        await u.viewModel.starteAbgleich()
        #expect(u.viewModel.vorschau == nil)
        #expect(u.viewModel.fehlermeldung == OrdnerAbgleichFehler.formatVersionZuNeu(gefunden: 9, unterstuetzt: 1).errorDescription)
        #expect(!u.viewModel.laeuft)

        await u.viewModel.schreibeInOrdner()
        #expect(u.viewModel.fehlermeldung?.contains("Formatversion 9") == true)
    }

    // MARK: Gemerkter Ordner

    @Test("Gemerkter Ordner: kein Ordner, gewählt, Fehler beim Wählen, nicht erreichbar, vergessen")
    func gemerkterOrdner() async throws {
        let ordner = FileManager.default.temporaryDirectory
            .appending(path: "OrdnerAbgleichViewKitOrdner-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        let standVerzeichnis = ordner.appending(path: "../stand-\(UUID().uuidString)").standardizedFileURL
        defer {
            try? FileManager.default.removeItem(at: ordner)
            try? FileManager.default.removeItem(at: standVerzeichnis)
        }
        let zugriff = TestZugriff()
        let store = OrdnerAbgleichStandStore(verzeichnis: standVerzeichnis)
        let vm = OrdnerAbgleichViewModel(domaene: TestDomaene(K.beispiel), zugriff: zugriff, standStore: store)

        #expect(vm.ordnerIstWaehlbar)
        #expect(vm.ordnerStatus == .keiner)
        #expect(!vm.kannSchreiben && !vm.hatGemerktenOrdner)
        #expect(vm.statusZeile == "Kein Ordner gewählt")

        vm.ordnerGewaehlt(.success(ordner.appending(path: "fehlt")))
        #expect(vm.fehlermeldung?.contains("ist kein Ordner") == true)
        #expect(vm.ordnerStatus == .keiner)

        vm.ordnerGewaehlt(.success(ordner))
        #expect(vm.fehlermeldung == nil)
        #expect(vm.ordnerPfad == ordner.path(percentEncoded: false))
        #expect(vm.standStatus == .keiner)

        await vm.schreibeInOrdner()
        #expect(vm.fehlermeldung == nil)
        #expect(FileManager.default.fileExists(atPath: ordner.appending(path: "ordner.yaml").path(percentEncoded: false)))
        if case .geladen = vm.standStatus {} else { Issue.record("Stand fehlt") }

        zugriff.aufloesenFehler = .bookmarkAufloesenFehlgeschlagen("weg")
        vm.aktualisiere()
        if case .nichtErreichbar(let meldung) = vm.ordnerStatus {
            #expect(meldung.contains("nicht mehr erreichbar"))
        } else {
            Issue.record("erwartet: nicht erreichbar")
        }
        #expect(!vm.kannSchreiben && vm.hatGemerktenOrdner)
        #expect(vm.statusZeile == "Ordner nicht erreichbar")

        zugriff.aufloesenFehler = nil
        vm.aktualisiere()
        vm.vergiss()
        #expect(zugriff.vergessen == 1)
        #expect(vm.ordnerStatus == .keiner)
        #expect(vm.letztesErgebnis == nil)
        #expect(store.beiseitegelegte(fuer: OrdnerDateisystemAblage(url: ordner).standSchluessel).count == 1,
                "Vergessen legt den Stand beiseite")
    }

    @Test("Fester Ordner: wird angelegt, ist nicht wählbar, Abgleich darüber")
    func festerOrdner() async throws {
        let ordner = FileManager.default.temporaryDirectory
            .appending(path: "OrdnerAbgleichViewKitFest-\(UUID().uuidString)/abgleich", directoryHint: .isDirectory)
        let stand = FileManager.default.temporaryDirectory.appending(path: "OrdnerAbgleichViewKitFestStand-\(UUID().uuidString)")
        defer {
            try? FileManager.default.removeItem(at: ordner.deletingLastPathComponent())
            try? FileManager.default.removeItem(at: stand)
        }
        let vm = OrdnerAbgleichViewModel(domaene: TestDomaene(K.beispiel), festerOrdner: ordner,
                                         standStore: OrdnerAbgleichStandStore(verzeichnis: stand))
        #expect(!vm.ordnerIstWaehlbar)
        #expect(vm.ordnerPfad != nil)
        await vm.schreibeInOrdner()
        #expect(vm.fehlermeldung == nil)
        #expect(FileManager.default.fileExists(atPath: ordner.appending(path: ViewKitUmgebung.n1).path(percentEncoded: false)))
        vm.vergiss()
        #expect(vm.ordnerPfad != nil, "Ein fester Ordner wird nicht vergessen")
    }

    @Test("Container-Hinweis: Pfad unter einer Wurzel, Symlinks aufgelöst")
    func appContainer() {
        #expect(OrdnerAbgleichViewModel.liegt("/a/b/c", inEinemVon: ["/a/b"]))
        #expect(OrdnerAbgleichViewModel.liegt("/a/b", inEinemVon: ["/a/b/"]))
        #expect(!OrdnerAbgleichViewModel.liegt("/a/bc", inEinemVon: ["/a/b"]))
        #expect(!OrdnerAbgleichViewModel.liegt("/a", inEinemVon: ["/"]))
    }
}
