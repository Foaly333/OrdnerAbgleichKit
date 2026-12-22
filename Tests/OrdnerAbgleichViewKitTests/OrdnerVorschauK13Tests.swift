//
//  OrdnerVorschauK13Tests.swift
//  OrdnerAbgleichViewKitTests
//
//  Vorhaben `2026-12-kit-kern`, K13 (Referenz R17): Die Vorschau zeigt an der Zeile, dass
//  sie bei den aktuell gewählten Entscheidungen nicht übernommen würde; „Anwenden (n)“
//  zählt sie nicht. Fehlende Dateien als „Datei wiederhergestellt“.
//

import Foundation
import Testing
@testable import OrdnerAbgleichCoreKit
@testable import OrdnerAbgleichViewKit
@testable import OrdnerAbgleichTestHilfen

@Suite("K13 in der Vorschau")
@MainActor
struct OrdnerVorschauK13Tests {

    private let n2 = OrdnerKennung(K.notiz2)
    private let n3 = OrdnerKennung(K.notiz3)

    @Test("Hinweis „wird nicht übernommen“ folgt der Entscheidung; Zähler und Erklärung ohne die Zeile")
    func hinweisJeEntscheidung() async throws {
        var z = K.beispiel
        z.notizen[K.notiz3]?.siehe = [K.notiz2]
        let u = ViewKitUmgebung(z)
        defer { u.aufraeumen() }
        try await u.schreibe()
        u.entferne(ViewKitUmgebung.n2)
        try u.ersetze(ViewKitUmgebung.n3 + "/notiz.yaml", "text: Drei", "text: Drei außen")
        let v = try await u.vorschau()

        #expect(v.nichtUebernommenHinweis(n3) == nil)
        #expect(v.anwendenTitel == "Anwenden (1)")

        v.entscheide(n2, .inAppLoeschen)
        #expect(v.nichtUebernommenHinweis(n3) == "Wird nicht übernommen, solange Notiz „Zweite“ in der App gelöscht wird (siehe).")
        #expect(v.anwendenTitel == "Anwenden (1 · 1 Löschung)")
        #expect(!v.anwendenErklaerung.contains("1 Objekt wird eingelesen"))
        #expect(v.anwendenErklaerung.contains("1 Zeile wird nicht übernommen"))
        let zeile = try #require(v.zeile(n3))
        #expect(v.detailHinweise(zeile).contains { $0.hasPrefix("Wird nicht übernommen, solange") })

        v.entscheide(n2, .wiederHinausschreiben)
        #expect(v.nichtUebernommenHinweis(n3) == nil)
        #expect(v.anwendenTitel == "Anwenden (2)")

        v.entscheide(n2, .inAppLoeschen)
        v.setze(n3, ausgewaehlt: false)
        #expect(v.nichtUebernommenHinweis(n3) == nil, "abgewählt: nichts anzukündigen")
    }

    @Test("Fehlende geteilte Datei: Zeile „Datei wiederhergestellt“ mit Pfad in der Kurzfassung")
    func wiederhergestellt() async throws {
        var z = K.beispiel
        let bild = Data("Bild".utf8)
        z.notizen[K.notiz3]?.bilder = [bild]
        let u = ViewKitUmgebung(z)
        defer { u.aufraeumen() }
        try await u.schreibe()
        u.entferne(TestBild.pfad(bild))
        let v = try await u.vorschau()
        let zeile = try #require(v.zeile(n3))
        #expect(zeile.einordnung == .hinaus(.wiederherstellen))
        #expect(v.status(zeile) == "Datei wiederhergestellt")
        #expect(v.kurzfassung(zeile)?.hasPrefix("fehlt im Ordner:") == true)
        #expect(v.anwendenTitel == "Hinausschreiben")
    }
}
