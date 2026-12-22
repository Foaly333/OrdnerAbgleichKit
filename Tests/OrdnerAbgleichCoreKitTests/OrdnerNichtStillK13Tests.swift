//
//  OrdnerNichtStillK13Tests.swift
//  OrdnerAbgleichCoreKitTests
//
//  Vorhaben `2026-12-kit-kern`, K13 (Referenz R9, R14, R17): Nichts wird still
//  übersprungen — was eine Entscheidung im selben Lauf unübernehmbar macht, zeigt schon
//  die Vorschau (abhängig von den aktuellen Entscheidungen), und das Ergebnis nennt es mit
//  demselben Grund. Weiche Verweise halten nicht auf. Eine außen fehlende Datei, die die
//  App noch hat, ist keine Ablehnung, sondern wird wieder hinausgeschrieben.
//

import Foundation
import Testing
@testable import OrdnerAbgleichCoreKit
@testable import OrdnerAbgleichTestHilfen

@Suite("K13: nichts still überspringen, weiche Verweise, fehlende Dateien")
@MainActor
struct OrdnerNichtStillK13Tests {

    static let zweite = "mappen/Alpha/Zweite.notiz"
    static let dritte = "ohne-mappe/Dritte.notiz/notiz.yaml"
    static let n2 = OrdnerKennung(K.notiz2)
    static let n3 = OrdnerKennung(K.notiz3)

    /// „Dritte“ verweist auf „Zweite“.
    static var zustand: TestZustand {
        var z = K.beispiel
        z.notizen[K.notiz3]?.siehe = [K.notiz2]
        return z
    }

    /// Lage des Prüfers (Befund G): Ziel außen gelöscht, die Verweisende außen geändert.
    private func lageG(_ art: AblageArt, weich: Bool) async throws -> (TestUmgebung, OrdnerAbgleichPlan) {
        let u = try TestUmgebung(art, Self.zustand, weicheVerweise: weich)
        try await u.schreibe()
        #expect(try await u.plane().alleUnveraendert)
        try u.entferne(Self.zweite)
        try u.ersetze(Self.dritte, "text: Drei", "text: Drei außen")
        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz2: "aussenGeloescht", K.notiz3: "herein.geaendert"])
        return (u, plan)
    }

    // MARK: Harter Verweis

    @Test("Harter Verweis auf außen Gelöschtes: Vorschau zeigt „wird nicht übernommen“ nur bei „In der App löschen“",
          arguments: AblageArt.allCases)
    func hartVorschauJeEntscheidung(art: AblageArt) async throws {
        let (u, plan) = try await lageG(art, weich: false)
        defer { u.aufraeumen() }
        let zeile = try #require(plan.zeile(Self.n3))
        #expect(zeile.haengtAn == [OrdnerAbhaengigkeit(ziel: Self.n2, stelle: "siehe", bedingung: .wirdGeloescht)])

        let auswahl = plan.standardAuswahl
        #expect(plan.nichtUebernommen(auswahl: auswahl, entscheidungen: .keine).isEmpty)
        let loeschen = plan.nichtUebernommen(auswahl: auswahl, entscheidungen: OrdnerEntscheidungen([Self.n2: .inAppLoeschen]))
        #expect(loeschen[Self.n3]?.wegen == [Self.n2])
        #expect(loeschen[Self.n3]?.grund == "Wird nicht übernommen, solange Notiz „Zweite“ in der App gelöscht wird (siehe).")
        // Entscheidung gewechselt: Der Hinweis verschwindet.
        #expect(plan.nichtUebernommen(auswahl: auswahl,
                                      entscheidungen: OrdnerEntscheidungen([Self.n2: .wiederHinausschreiben])).isEmpty)
        // Abgewählt: nichts einzulesen, nichts zu melden.
        #expect(plan.nichtUebernommen(auswahl: [], entscheidungen: OrdnerEntscheidungen([Self.n2: .inAppLoeschen])).isEmpty)
    }

    @Test("Harter Verweis, „Wieder hinausschreiben“: die Verweisende wird übernommen, nichts übersprungen",
          arguments: AblageArt.allCases)
    func hartWiederHinaus(art: AblageArt) async throws {
        let (u, plan) = try await lageG(art, weich: false)
        defer { u.aufraeumen() }
        let ergebnis = try await u.wendeAn(plan, entscheidungen: OrdnerEntscheidungen([Self.n2: .wiederHinausschreiben]))
        #expect(ergebnis.eingelesen.uebersprungen.isEmpty)
        #expect(u.domaene.zustand.notizen[K.notiz3]?.text == "Drei außen")
        #expect(u.daten(Self.zweite + "/notiz.yaml") != nil)
        #expect(try await u.plane().alleUnveraendert)
    }

    // MARK: Weicher Verweis

    @Test("Weicher Verweis auf im selben Lauf Gelöschtes: übernommen, Verweis fällt in der App weg, zweiter Plan leer",
          arguments: AblageArt.allCases)
    func weichUebernommen(art: AblageArt) async throws {
        let (u, plan) = try await lageG(art, weich: true)
        defer { u.aufraeumen() }
        #expect(plan.zeile(Self.n3)?.haengtAn.isEmpty == true)
        let entscheidungen = OrdnerEntscheidungen([Self.n2: .inAppLoeschen])
        #expect(plan.nichtUebernommen(auswahl: plan.standardAuswahl, entscheidungen: entscheidungen).isEmpty)

        let ergebnis = try await u.wendeAn(plan, entscheidungen: entscheidungen)
        #expect(ergebnis.eingelesen.uebersprungen.isEmpty)
        #expect(ergebnis.eingelesen.geaendert == [Self.n3])
        #expect(u.domaene.zustand.notizen[K.notiz2] == nil)
        #expect(u.domaene.zustand.notizen[K.notiz3]?.text == "Drei außen")
        #expect(u.domaene.zustand.notizen[K.notiz3]?.siehe == [])
        #expect(u.text(Self.dritte)?.contains(K.notiz2) == false)
        #expect(try await u.plane().alleUnveraendert)
    }

    @Test("Weicher Verweis auf etwas, das es nirgends gibt: nicht abgelehnt, die Domäne lässt ihn fallen",
          arguments: AblageArt.allCases)
    func weichInsLeere(art: AblageArt) async throws {
        let u = try TestUmgebung(art, weicheVerweise: true)
        defer { u.aufraeumen() }
        try await u.schreibe()
        let neu = K.k(43)
        try u.schreibe("ohne-mappe/L.notiz/notiz.yaml", "kennung: \(neu)\ntitel: L\ntext: l\nsiehe:\n- kennung: \(K.k(99))\n")
        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [neu: "herein.neu"])
        let ergebnis = try await u.wendeAn(plan)
        #expect(ergebnis.eingelesen.uebersprungen.isEmpty)
        #expect(u.domaene.zustand.notizen[neu]?.siehe == [])
        #expect(try await u.plane().alleUnveraendert)
    }

    // MARK: Nicht gewähltes neues Ziel

    @Test("Verweis auf eine neue Notiz: „wird nicht übernommen“ genau dann, wenn sie abgewählt ist; Ergebnis mit demselben Grund",
          arguments: AblageArt.allCases)
    func neuesZielAbgewaehlt(art: AblageArt) async throws {
        let u = try TestUmgebung(art)
        defer { u.aufraeumen() }
        try await u.schreibe()
        let y = OrdnerKennung(K.k(42))
        try u.schreibe("ohne-mappe/Y.notiz/notiz.yaml", "kennung: \(y.text)\ntitel: Y\ntext: y\n")
        try u.ersetze(Self.dritte, "text: Drei", "text: Drei\nsiehe:\n- kennung: \(y.text)")
        let plan = try await u.plane()
        #expect(plan.zeile(Self.n3)?.haengtAn == [OrdnerAbhaengigkeit(ziel: y, stelle: "siehe", bedingung: .wirdEingelesen)])
        #expect(plan.nichtUebernommen(auswahl: [Self.n3, y], entscheidungen: .keine).isEmpty)
        let vorhersage = try #require(plan.nichtUebernommen(auswahl: [Self.n3], entscheidungen: .keine)[Self.n3])
        #expect(vorhersage.grund == "Wird nicht übernommen, solange Notiz „Y“ nicht übernommen wird (siehe).")

        let ergebnis = try await u.wendeAn(plan, auswahl: [Self.n3])
        #expect(ergebnis.eingelesen.uebersprungen.map(\.kennung) == [Self.n3])
        #expect(ergebnis.eingelesen.uebersprungen.first?.grund == vorhersage.grund)
        #expect(u.domaene.zustand.notizen[K.notiz3]?.siehe == [])
    }

    @Test("Kette: hängt an einer Zeile, die selbst nicht übernommen werden kann (Fixpunkt)")
    func kette() async throws {
        let u = try TestUmgebung(.speicher)
        defer { u.aufraeumen() }
        try await u.schreibe()
        let y = OrdnerKennung(K.k(42)), z = OrdnerKennung(K.k(44))
        try u.schreibe("ohne-mappe/Z.notiz/notiz.yaml", "kennung: \(z.text)\ntitel: Z\ntext: z\n")
        try u.schreibe("ohne-mappe/Y.notiz/notiz.yaml", "kennung: \(y.text)\ntitel: Y\ntext: y\nsiehe:\n- kennung: \(z.text)\n")
        try u.ersetze(Self.dritte, "text: Drei", "text: Drei\nsiehe:\n- kennung: \(y.text)")
        let plan = try await u.plane()
        let ohneZ = plan.nichtUebernommen(auswahl: [Self.n3, y], entscheidungen: .keine)
        #expect(Set(ohneZ.keys) == [Self.n3, y])
        #expect(ohneZ[Self.n3]?.grund == "Wird nicht übernommen, weil Notiz „Y“ nicht übernommen werden kann (siehe).")
        let ergebnis = try await u.wendeAn(plan, auswahl: [Self.n3, y])
        #expect(Set(ergebnis.eingelesen.uebersprungen.map(\.kennung)) == [Self.n3, y])
    }

    // MARK: Fehlende Datei (R14 erweitert)

    static let bild = Data("geteiltes Bild".utf8)

    private func lageH(_ art: AblageArt) async throws -> TestUmgebung {
        var z = K.beispiel
        z.notizen[K.notiz2]?.bilder = [Self.bild]
        z.notizen[K.notiz3]?.bilder = [Self.bild]
        let u = try TestUmgebung(art, z)
        try await u.schreibe()
        #expect(try await u.plane().alleUnveraendert)
        try u.entferne(TestBild.pfad(Self.bild))
        return u
    }

    @Test("Geteiltes Bild außen gelöscht: keine Ablehnung, „hinaus: Datei wiederhergestellt“; „In Ordner schreiben“ stellt es her",
          arguments: AblageArt.allCases)
    func fehlendeDateiSchreiben(art: AblageArt) async throws {
        let u = try await lageH(art)
        defer { u.aufraeumen() }
        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz2: "hinaus.wiederherstellen", K.notiz3: "hinaus.wiederherstellen"])
        #expect(plan.zeile(Self.n3)?.wiederherzustellen == [TestBild.pfad(Self.bild)])
        try await u.schreibe()
        #expect(u.daten(TestBild.pfad(Self.bild)) == Self.bild)
        #expect(try await u.plane().alleUnveraendert)
    }

    @Test("Geteiltes Bild außen gelöscht: der Abgleich schreibt es zurück", arguments: AblageArt.allCases)
    func fehlendeDateiAbgleich(art: AblageArt) async throws {
        let u = try await lageH(art)
        defer { u.aufraeumen() }
        let plan = try await u.plane()
        let ergebnis = try await u.wendeAn(plan)
        #expect(ergebnis.hinaus.geschrieben.contains(TestBild.pfad(Self.bild)))
        #expect(u.daten(TestBild.pfad(Self.bild)) == Self.bild)
        #expect(try await u.plane().alleUnveraendert)
    }

    @Test("Bild fehlt und der Verweis darauf ist außen entfernt: normale Änderung", arguments: AblageArt.allCases)
    func bildVerweisEntfernt(art: AblageArt) async throws {
        let u = try await lageH(art)
        defer { u.aufraeumen() }
        try u.schreibe(Self.dritte, "kennung: \(K.notiz3)\ntitel: Dritte\ntext: Drei\n")
        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz2: "hinaus.wiederherstellen", K.notiz3: "herein.geaendert"])
        try await u.wendeAn(plan)
        #expect(u.domaene.zustand.notizen[K.notiz3]?.bilder == [])
        #expect(u.daten(TestBild.pfad(Self.bild)) == Self.bild, "Zweite nennt es weiter")
        #expect(try await u.plane().alleUnveraendert)
    }

    @Test("Bild fehlt und die YAML ist sonst außen geändert: bleibt abgelehnt; die andere Notiz stellt das Bild her",
          arguments: AblageArt.allCases)
    func bildFehltYamlGeaendert(art: AblageArt) async throws {
        let u = try await lageH(art)
        defer { u.aufraeumen() }
        try u.ersetze(Self.dritte, "text: Drei", "text: Drei außen")
        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz2: "hinaus.wiederherstellen", K.notiz3: "abgelehnt"])
        try await u.schreibe()
        #expect(u.daten(TestBild.pfad(Self.bild)) == Self.bild)
        #expect(u.text(Self.dritte)?.contains("Drei außen") == true, "abgelehnte Fassung bleibt unangetastet")
        // Mit dem Bild ist die Änderung lesbar.
        #expect(u.abweichungen(try await u.plane()) == [K.notiz3: "herein.geaendert"])
    }
}
