//
//  OrdnerAbgleichVorschauViewModelTests.swift
//  OrdnerAbgleichViewKitTests
//
//  Vorschau: Gruppierung, Abwahl, Entscheidungen samt Bestätigung, Massenlösch-
//  Warnung, Neubeginn, „Plan veraltet“, Fehlerpfade, große Pläne; Texte.
//

import Foundation
import Testing
@testable import OrdnerAbgleichCoreKit
@testable import OrdnerAbgleichViewKit
@testable import OrdnerAbgleichTestHilfen

@Suite("Vorschau")
@MainActor
struct OrdnerAbgleichVorschauViewModelTests {

    private let n1 = OrdnerKennung(K.notiz1)
    private let n2 = OrdnerKennung(K.notiz2)
    private let n3 = OrdnerKennung(K.notiz3)

    /// Außen: Notiz 1 geändert, Notiz 2 nach Beta verschoben, Notiz 3 gelöscht, eine
    /// Notiz neu; in der App: ein Schlagwort umbenannt.
    private func gemischt(_ u: ViewKitUmgebung) async throws -> OrdnerAbgleichVorschauViewModel {
        try await u.schreibe()
        try u.ersetze(ViewKitUmgebung.n1, "text: Eins", "text: Eins und mehr")
        u.verschiebe(ViewKitUmgebung.n2, "mappen/Beta/Zweite.notiz")
        u.entferne(ViewKitUmgebung.n3)
        u.schreibe("ohne-mappe/Neu.notiz/notiz.yaml", "kennung: \(K.k(31))\ntitel: Neu\ntext: Hallo\n")
        u.domaene.zustand.schlagworte[K.wortA] = "grün"
        return try await u.vorschau()
    }

    // MARK: Gruppierung

    @Test("Gruppen je Einordnung in fester Reihenfolge, mit Zählern, Status und Kurzfassung")
    func gruppierung() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        let v = try await gemischt(u)

        #expect(v.gruppen == [.hereinNeu, .hereinGeaendert, .hereinVerschoben, .aussenGeloescht, .hinaus])
        #expect(v.zeilen(in: .hereinNeu).map(\.kennung) == [OrdnerKennung(K.k(31))])
        #expect(v.zeilen(in: .hereinGeaendert).map(\.kennung) == [n1])
        #expect(v.zeilen(in: .aussenGeloescht).map(\.kennung) == [n3])
        #expect(v.zaehlerText(.hereinNeu) == "1 von 1")
        #expect(v.zaehlerText(.aussenGeloescht) == "0 von 1 entschieden")
        #expect(v.zaehlerText(.hinaus) == "1")
        #expect(v.kopfZaehler.map(\.anzahl) == [1, 1, 1, 1, 1])

        let zeile1 = try #require(v.zeile(n1))
        #expect(v.status(zeile1) == "geändert")
        #expect(v.darstellung(zeile1).symbol == "note.text")
        #expect(v.kurzfassung(zeile1) == "1 Feld")
        #expect(v.pfad(zeile1) == "…/Erste.notiz/notiz.yaml")
        let zeile2 = try #require(v.zeile(n2))
        #expect(v.kurzfassung(zeile2)?.hasPrefix("nach „Beta“") == true)
        let zeile3 = try #require(v.zeile(n3))
        #expect(v.moeglicheEntscheidungen(zeile3) == [.inAppLoeschen, .wiederHinausschreiben])
        #expect(v.loeschHinweise(zeile3).isEmpty)
        #expect(v.sammelEntscheidungen(.aussenGeloescht) == [.inAppLoeschen, .wiederHinausschreiben])
        #expect(v.sammelEntscheidungen(.hereinNeu).isEmpty)
        #expect(v.detailHinweise(zeile3).first?.contains("Ohne Entscheidung bleibt die Zeile unangetastet") == true)
        #expect(v.entscheidungsErklaerung(n3) == OrdnerAbgleichVorschauViewModel.offenErklaerung)
        #expect(v.anwendenErklaerung.contains("1 Konflikt bzw. Löschung ohne Entscheidung bleibt unangetastet."))
        #expect(v.anwendenTitel == "Anwenden (3)")
        #expect(!v.hatAenderungen)

        v.klappe(.hinaus)
        #expect(v.istEingeklappt(.hinaus))
        v.klappe(.hinaus)
        #expect(!v.istEingeklappt(.hinaus))
    }

    // MARK: Abwahl

    @Test("Abwahl je Zeile und je Gruppe; Abgewähltes bleibt in App und Ordner unverändert")
    func abwahl() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        let v = try await gemischt(u)

        v.wechsle(n1)
        #expect(!v.istAusgewaehlt(n1))
        #expect(v.zaehlerText(.hereinGeaendert) == "0 von 1")
        #expect(v.hatAenderungen)
        v.setze(n3, ausgewaehlt: true)
        #expect(!v.istAusgewaehlt(n3), "nicht wählbare Zeilen bleiben unberührt")
        v.waehleKeine(.hereinVerschoben)
        #expect(v.anzahlAusgewaehlt(in: .hereinVerschoben) == 0)
        v.waehleAlle(.hereinVerschoben)
        #expect(v.anzahlAusgewaehlt(in: .hereinVerschoben) == 1)
        #expect(v.anzahlAusgewaehlt == 2)
        #expect(v.anwendenErklaerung.contains("1 abgewählte Zeile bleibt unverändert."))
        #expect(v.verwerfenText == "Die geänderte Auswahl geht verloren; angewendet wird nichts.")

        await v.wendeAn()
        let ergebnis = try #require(u.viewModel.letztesAnwendeErgebnis)
        #expect(ergebnis.nichtAusgewaehlt == 1)
        #expect(u.domaene.zustand.notizen[K.notiz1]?.text == "Eins", "abgewählt: nicht eingelesen")
        #expect(u.text(ViewKitUmgebung.n1)?.contains("Eins und mehr") == true, "abgewählt: im Ordner unangetastet")
        #expect(u.domaene.zustand.notizen[K.notiz2]?.mappe == K.mappeB)
        #expect(u.domaene.zustand.notizen[K.k(31)]?.text == "Hallo")
        #expect(u.viewModel.offenGebliebenText?.contains("1 nicht ausgewählt") == true)
    }

    // MARK: Entscheidungen

    @Test("Konflikt: nur angebotene Entscheidungen; Unwiderrufliches erst nach Bestätigung")
    func konfliktEntscheidung() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        try await u.schreibe()
        try u.ersetze(ViewKitUmgebung.n1, "text: Eins", "text: Ordner")
        u.domaene.zustand.notizen[K.notiz1]?.text = "App"
        let v = try await u.vorschau()

        #expect(v.gruppen == [.konflikte])
        #expect(v.anwendenTitel == "Anwenden (0)")
        #expect(!v.kannAnwenden, "nichts einzulesen, nichts hinauszuschreiben")
        v.entscheide(n1, .inAppLoeschen)
        #expect(v.entscheidung(n1) == nil, "nicht angeboten")
        v.entscheide(n1, .ordnerUebernehmen)
        #expect(v.entscheidung(n1) == .ordnerUebernehmen)
        #expect(v.zaehlerText(.konflikte) == "1 von 1 entschieden")
        #expect(v.entscheidungsErklaerung(n1).contains("eingelesen"))
        #expect(v.brauchtBestaetigung)
        #expect(v.bestaetigungsZeilen == ["1 Fassung in der App wird durch die des Ordners ersetzt."])

        await v.wendeAn()
        #expect(v.zeigtBestaetigung)
        #expect(u.domaene.zustand.notizen[K.notiz1]?.text == "App", "ohne Bestätigung nichts angewendet")
        #expect(u.viewModel.vorschau != nil)

        await v.bestaetigeUndWendeAn()
        #expect(u.domaene.zustand.notizen[K.notiz1]?.text == "Ordner")
        #expect(u.viewModel.vorschau == nil)
        #expect(u.viewModel.letztesAnwendeErgebnis?.konflikteEntschieden == 1)
    }

    @Test("Konflikt ohne Entscheidung: bleibt unangetastet; „Offen lassen“ nimmt eine Entscheidung zurück")
    func konfliktOffen() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        try await u.schreibe()
        try u.ersetze(ViewKitUmgebung.n1, "text: Eins", "text: Ordner")
        u.domaene.zustand.notizen[K.notiz1]?.text = "App"
        u.domaene.zustand.schlagworte[K.wortB] = "gelb"
        let v = try await u.vorschau()

        v.entscheideAlle(.konflikte, .appBehalten)
        #expect(v.entscheidung(n1) == .appBehalten)
        #expect(v.bestaetigungsZeilen.first?.contains("überschrieben") == true)
        v.entscheide(n1, nil)
        #expect(v.entscheidung(n1) == nil)
        #expect(v.zaehlerText(.konflikte) == "0 von 1 entschieden")
        #expect(!v.brauchtBestaetigung)
        #expect(v.anwendenTitel == "Hinausschreiben")

        await v.wendeAn()
        let ergebnis = try #require(u.viewModel.letztesAnwendeErgebnis)
        #expect(ergebnis.offeneKonflikte == 1)
        #expect(u.domaene.zustand.notizen[K.notiz1]?.text == "App")
        #expect(u.text(ViewKitUmgebung.n1)?.contains("text: Ordner") == true)
        #expect(u.text("schlagworte.yaml")?.contains("gelb") == true)
    }

    @Test("In der App gelöscht: Im Ordner entfernen legt in den Papierkorb; Bestätigung nennt ihn")
    func inAppGeloescht() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        try await u.schreibe()
        u.domaene.zustand.notizen[K.notiz3] = nil
        let v = try await u.vorschau()
        #expect(v.gruppen == [.inAppGeloescht])
        v.entscheide(n3, .imOrdnerEntfernen)
        #expect(v.anzahlLoeschungen == 1)
        #expect(v.anwendenTitel == "Anwenden (1 · 1 Löschung)")
        #expect(v.bestaetigungsZeilen == ["1 Objekt wird im Ordner in den Papierkorb-Ordner .papierkorb/ verschoben."])
        await v.wendeAn()
        await v.bestaetigeUndWendeAn()
        #expect(u.text("ohne-mappe/Dritte.notiz/notiz.yaml") == nil)
        #expect(u.viewModel.papierkorbPfade.contains { $0.hasSuffix("ohne-mappe/Dritte.notiz/notiz.yaml") })
    }

    @Test("Massenlösch-Warnung: Sammel-Löschen gesperrt, jedes Löschen mit zweiter Bestätigung, dann angewendet")
    func massenLoeschung() async throws {
        var zustand = TestZustand()
        for n in 1...6 { zustand.notizen[K.k(100 + n)] = TestNotiz(titel: "N\(n)", text: "\(n)") }
        let u = ViewKitUmgebung(zustand, konfiguration: .init(grosseDateiAb: 64, mindestLoeschungen: 3))
        defer { u.aufraeumen() }
        try await u.schreibe()
        for n in 1...4 { u.entferne("ohne-mappe/N\(n).notiz") }
        let v = try await u.vorschau()

        #expect(v.loeschWarnung?.contains("4 von 6") == true)
        #expect(!v.kannSammeln(.inAppLoeschen))
        v.entscheideAlle(.aussenGeloescht, .inAppLoeschen)
        #expect(v.anzahlEntscheidungen == 0, "Sammel-Löschen gesperrt")

        let erste = OrdnerKennung(K.k(101))
        v.entscheide(erste, .inAppLoeschen)
        #expect(v.entscheidung(erste) == nil)
        #expect(v.ausstehendeLoeschung == erste)
        #expect(v.ausstehendeLoeschungText?.contains("Im Ordner fehlen 4 Objekte") == true)
        v.verwirfAusstehendeLoeschung()
        #expect(v.entscheidung(erste) == nil)

        v.entscheide(erste, .inAppLoeschen)
        v.bestaetigeAusstehendeLoeschung()
        #expect(v.entscheidung(erste) == .inAppLoeschen)
        #expect(v.bestaetigungsZeilen.contains { $0.contains("Massenlösch-Warnung") })

        await v.wendeAn()
        #expect(v.zeigtBestaetigung)
        await v.bestaetigeUndWendeAn()
        #expect(v.fehlermeldung == nil)
        #expect(u.domaene.zustand.notizen[K.k(101)] == nil)
        #expect(u.domaene.zustand.notizen.count == 5)
        #expect(u.viewModel.letztesAnwendeErgebnis?.offeneLoeschungen == 3)
    }

    @Test("Neubeginn: Hinweis oben, nicht doppelt bei den Hinweisen; alles „hinaus“")
    func neubeginn() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        try await u.schreibe()
        u.speicher.dateien = [:]
        let v = try await u.vorschau()
        #expect(v.neubeginnHinweis?.contains("Der Ordner ist leer") == true)
        #expect(!v.hinweise.contains { $0 == v.neubeginnHinweis })
        #expect(v.gruppen == [.hinaus])
        #expect(v.standText.contains("verworfen"))
        #expect(v.anwendenTitel == "Hinausschreiben")
        await v.wendeAn()
        #expect(u.text(ViewKitUmgebung.n1) != nil)
    }

    // MARK: Plan veraltet

    @Test("Plan veraltet: nichts angewendet, „Neu berechnen“; Auswahl und Entscheidungen bleiben, Neues ist gewählt")
    func planVeraltet() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        let v = try await gemischt(u)
        v.wechsle(n1)
        v.entscheide(n3, .wiederHinausschreiben)

        u.schreibe("ohne-mappe/Spaet.notiz/notiz.yaml", "kennung: \(K.k(32))\ntitel: Spät\ntext: x\n")
        await v.wendeAn()
        #expect(v.istVeraltet)
        #expect(v.fusszeile == .veraltet(OrdnerAbgleichFehler.planVeraltet.errorDescription ?? ""))
        #expect(v.listenFehler == nil)
        #expect(!v.kannAnwenden)
        #expect(u.viewModel.vorschau != nil)
        #expect(u.domaene.zustand.notizen[K.notiz2]?.mappe == K.mappeA, "nichts angewendet")

        await v.berechneNeu()
        #expect(!v.istVeraltet)
        #expect(v.fehlermeldung == nil)
        #expect(!v.istAusgewaehlt(n1), "Abwahl bleibt")
        #expect(v.istAusgewaehlt(OrdnerKennung(K.k(32))), "Neues ist gewählt")
        #expect(v.entscheidung(n3) == .wiederHinausschreiben)
        #expect(v.zaehlerText(.hereinNeu) == "2 von 2")
        await v.wendeAn()
        #expect(u.viewModel.vorschau == nil)
        #expect(u.text("ohne-mappe/Dritte.notiz/notiz.yaml") != nil, "wieder hinausgeschrieben")
    }

    // MARK: Fehler

    @Test("Einlesen scheitert: deutsche Meldung, Vorschau bleibt offen, Bestand unverändert")
    func einlesenScheitert() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        try await u.schreibe()
        try u.ersetze(ViewKitUmgebung.n1, "text: Eins", "text: Eins!")
        let v = try await u.vorschau()
        u.domaene.scheitertBeimEinlesen = true
        await v.wendeAn()
        #expect(v.fehlermeldung?.contains("Das Einlesen ist gescheitert; der Bestand ist unverändert.") == true)
        if case .fehler = v.fusszeile {} else { Issue.record("Fußzeile: \(v.fusszeile)") }
        #expect(v.listenFehler != nil)
        #expect(!v.laeuft && !v.istVeraltet && v.kannAnwenden)
        #expect(u.viewModel.vorschau != nil)
        #expect(u.domaene.zustand.notizen[K.notiz1]?.text == "Eins")
    }

    @Test("Abgelehnte Datei: eigene Gruppe mit Grund, nie wählbar, keine Entscheidung")
    func abgelehnt() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        try await u.schreibe()
        u.schreibe(ViewKitUmgebung.n1, "kennung: \(K.notiz1)\ntitel: [kaputt\n")
        let v = try await u.vorschau()
        #expect(v.gruppen == [.abgelehnt])
        let zeile = try #require(v.zeilen(in: .abgelehnt).first)
        #expect(!zeile.istWaehlbar)
        #expect(v.moeglicheEntscheidungen(zeile).isEmpty)
        #expect(v.kurzfassung(zeile)?.isEmpty == false)
        #expect(v.anwendenErklaerung.contains("Abgelehntes wird weder eingelesen noch überschrieben."))
    }

    // MARK: Große Pläne

    @Test("Zehntausende Zeilen: große Gruppen eingeklappt, Zähler ohne Neuzählen")
    func grosserPlan() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        let n = 20_000
        let zeilen = (0..<n).map { i in
            OrdnerPlanZeile(kennung: OrdnerKennung(K.k(1000 + i)), art: TestArt.notiz, titel: "N\(i)",
                            einordnung: i.isMultiple(of: 2) ? .herein(.neu) : .hinaus(.neu), ordnerPfad: "x/N\(i).notiz/notiz.yaml")
        }
        let plan = OrdnerAbgleichPlan(zeilen: zeilen, arten: [TestArt.notiz: u.domaene.darstellung(TestArt.notiz)])
        let v = OrdnerAbgleichVorschauViewModel(plan: plan, anbindung: u.viewModel.anbindung) { _, _ in }
        #expect(v.gruppen == [.hereinNeu, .hinaus])
        #expect(v.istEingeklappt(.hereinNeu) && v.istEingeklappt(.hinaus))
        #expect(v.hinausIstKompakt)
        #expect(v.hinausZaehler.first?.anzahl == n / 2)
        #expect(v.zaehlerText(.hereinNeu) == "10000 von 10000")
        let k = OrdnerKennung(K.k(1000))
        v.wechsle(k)
        #expect(v.zaehlerText(.hereinNeu) == "9999 von 10000")
        #expect(v.zeile(OrdnerKennung(K.k(1000 + n - 1)))?.titel == "N\(n - 1)")
        v.waehleKeine(.hereinNeu)
        #expect(v.anzahlAusgewaehlt == 0)
    }

    // MARK: Texte

    @Test("Kurzpfad: Elternordner und Name, getrennt gekürzt")
    func kurzPfad() {
        #expect(OrdnerVorschauText.kurzPfad("a.yaml") == "a.yaml")
        #expect(OrdnerVorschauText.kurzPfad("m/a.yaml") == "m/a.yaml")
        #expect(OrdnerVorschauText.kurzPfad("x/m/a.yaml") == "…/m/a.yaml")
        let lang = String(repeating: "x", count: 60) + ".yaml"
        let kurz = OrdnerVorschauText.kurzPfad("m/" + lang)
        #expect(kurz.hasSuffix("….yaml"))
        #expect(kurz.count <= 2 + OrdnerVorschauText.nameHoechstlaenge)
    }

    @Test("Textvergleich: Zeilen entfernt/neu/gleich; lange Vergleiche gekürzt")
    func textVergleich() {
        #expect(OrdnerVorschauText.vergleiche(alt: "a\nb\nc", neu: "a\nB\nc")
                == [.gleich("a"), .entfernt("b"), .neu("B"), .gleich("c")])
        #expect(OrdnerVorschauText.vergleiche(alt: nil, neu: "x") == [.neu("x")])
        let alt = (1...100).map(String.init).joined(separator: "\n")
        let neu = alt.replacingOccurrences(of: "\n50\n", with: "\nfünfzig\n")
        let gekuerzt = OrdnerVorschauText.textVergleich(OrdnerTextAenderung(bezeichnung: "t", alt: alt, neu: neu),
                                                        vollstaendig: false)
        #expect(gekuerzt.istGekuerzt)
        #expect(gekuerzt.zeilen.first == .auslassung(47))
        #expect(gekuerzt.zeilen.contains(.neu("fünfzig")))
        let voll = OrdnerVorschauText.textVergleich(OrdnerTextAenderung(bezeichnung: "t", alt: alt, neu: neu), vollstaendig: true)
        #expect(!voll.istGekuerzt && voll.zeilen.count == 101)
    }

    @Test("Vorprüfung der App: Grund in der Gruppe „Abgelehnt“, gesperrte Entscheidung nicht angeboten, mit Hinweis")
    func vorpruefung() async throws {
        let u = ViewKitUmgebung()
        defer { u.aufraeumen() }
        try await u.schreibe()
        u.domaene.gesperrteMappen = [K.mappeB]
        u.schreibe("mappen/Beta/Neu.notiz/notiz.yaml", "kennung: \(K.k(31))\ntitel: Neu\ntext: Hallo\n")
        u.verschiebe(ViewKitUmgebung.n3, "mappen/Beta/Dritte.notiz")
        u.domaene.zustand.notizen[K.notiz3]?.text = "Drei in der App"
        let v = try await u.vorschau()

        let neu = OrdnerKennung(K.k(31))
        let grund = "Die Mappe „Beta“ ist gesperrt; Notizen dürfen nicht hinein."
        #expect(v.zeilen(in: .abgelehnt).map(\.kennung) == [neu])
        let abgelehnt = try #require(v.zeile(neu))
        #expect(v.kurzfassung(abgelehnt) == grund)
        #expect(!v.istAusgewaehlt(neu))

        #expect(v.zeilen(in: .konflikte).map(\.kennung) == [n3])
        let konflikt = try #require(v.zeile(n3))
        #expect(v.moeglicheEntscheidungen(konflikt) == [.appBehalten])
        #expect(v.sperrHinweis(konflikt) == "„Ordner übernehmen“ ist nicht möglich: \(grund)")
        v.entscheide(n3, .ordnerUebernehmen)
        #expect(v.entscheidung(n3) == nil)
        v.entscheide(n3, .appBehalten)
        #expect(v.entscheidung(n3) == .appBehalten)
    }

    @Test("Kurzfassung und Fortschritt als Satz")
    func kurzfassungUndFortschritt() {
        let differenz = OrdnerDifferenz(felder: [OrdnerFeldAenderung(feld: "Lage", alt: nil, neu: "„Beta“ (x)"),
                                                 OrdnerFeldAenderung(feld: "text", alt: "a", neu: "b")],
                                        texte: [OrdnerTextAenderung(bezeichnung: "t", alt: "a", neu: "b")])
        #expect(OrdnerVorschauText.kurzfassung(differenz) == "1 Feld, 1 Text")
        #expect(OrdnerVorschauText.kurzfassungVerschoben(differenz) == "nach „Beta“, 1 Feld, 1 Text")
        #expect(OrdnerVorschauText.fortschritt(OrdnerFortschritt(abschnitt: .schreiben, erledigt: 3, gesamt: 9))
                == "Dateien abgleichen: 3 von 9")
        #expect(OrdnerVorschauText.anteil(OrdnerFortschritt(abschnitt: .schreiben, erledigt: 3, gesamt: 6)) == 0.5)
        #expect(OrdnerVorschauText.anteil(OrdnerFortschritt(abschnitt: .ordner)) == nil)
    }
}
