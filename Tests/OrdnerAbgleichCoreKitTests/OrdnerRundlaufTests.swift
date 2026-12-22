//
//  OrdnerRundlaufTests.swift
//  OrdnerAbgleichCoreKitTests
//
//  Rundläufe mit der Testdomäne — jeweils gegen einen temporären Ordner und gegen
//  die Speicher-Ablage.
//

import Foundation
import Testing
import OrdnerAbgleichCoreKit
@testable import OrdnerAbgleichTestHilfen

@Suite("Rundlauf mit der Testdomäne")
@MainActor
struct OrdnerRundlaufTests {

    static let n1 = "mappen/Alpha/Erste.notiz/notiz.yaml"
    static let n2 = "mappen/Alpha/Zweite.notiz/notiz.yaml"
    static let n3 = "ohne-mappe/Dritte.notiz/notiz.yaml"
    static let bild = "mappen/Alpha/Erste.notiz/anhaenge/bild.bin"
    static let worte = "schlagworte.yaml"

    // MARK: Schreiben

    @Test("Erstes Schreiben: alle Dateien und Manifest; Anhänge erst beim Schreiben geladen; danach alles unverändert",
          arguments: AblageArt.allCases)
    func erstesSchreiben(art: AblageArt) async throws {
        let u = try TestUmgebung(art)
        defer { u.aufraeumen() }

        let vorher = try await u.plane()
        #expect(vorher.stand == .keiner)
        #expect(vorher.zeilen.count == 7)
        #expect(vorher.zeilen.allSatisfy { $0.einordnung == .hinaus(.neu) })
        #expect(vorher.zeilen.map(\.art).first == TestArt.mappe, "nach Rang sortiert")
        #expect(u.domaene.ladeZaehler.anzahl == 0)

        let ergebnis = try await u.schreibe()
        #expect(try u.pfade() == [
            "mappen/Alpha/Erste.notiz/anhaenge/bild.bin",
            "mappen/Alpha/Erste.notiz/anhaenge/klein.txt",
            Self.n1, Self.n2,
            "mappen/Alpha/mappe.yaml",
            "mappen/Beta/mappe.yaml",
            Self.n3,
            "ordner.yaml",
            Self.worte,
        ])
        #expect(ergebnis.geschrieben.count == 9)
        #expect(u.domaene.ladeZaehler.anzahl == 2, "jeder Anhang genau einmal geladen")
        #expect(u.daten(Self.bild) == Data(repeating: 7, count: 200))
        #expect(u.text("ordner.yaml") == "formatVersion: 1\n")
        #expect(u.text(Self.n1)?.contains("kennung: \(K.notiz1)") == true)

        let danach = try await u.plane()
        #expect(danach.alleUnveraendert, "\(u.abweichungen(danach))")
        guard case .geladen = danach.stand else {
            Issue.record("kein Stand nach dem Schreiben")
            return
        }

        let zweiter = try await u.schreibe()
        #expect(zweiter.geschrieben.isEmpty)
        #expect(zweiter.unveraendert == 9)
        #expect(u.domaene.ladeZaehler.anzahl == 2, "unveränderte Anhänge werden nicht geladen")
    }

    @Test("Große Dateien im Ordner bleiben auf der Platte (träge, über ihren Hash)")
    func grosseDateienTraege() async throws {
        let u = try TestUmgebung(.ordner)
        defer { u.aufraeumen() }
        try await u.schreibe()
        let bestand = try OrdnerDateisystemAblage(url: u.ordnerURL).liesBestand(u.domaene.konfiguration.leseRegeln)
        let bild = try #require(bestand[Self.bild])
        #expect(bild.istTraege)
        #expect(bild.dateiURL != nil)
        #expect(bild.hash == OrdnerHash.hex(Data(repeating: 7, count: 200)))
        #expect(bestand["mappen/Alpha/mappe.yaml"]?.istTraege == false, "kleine Dateien im Speicher")
        #expect(bestand.keys.allSatisfy { !$0.hasPrefix(".papierkorb") })
    }

    // MARK: Herein

    @Test("Außen geändert: herein mit Differenz, eingelesen, danach unverändert", arguments: AblageArt.allCases)
    func aussenGeaendert(art: AblageArt) async throws {
        let u = try TestUmgebung(art)
        defer { u.aufraeumen() }
        try await u.schreibe()
        try u.ersetze(Self.n1, "text: Eins", "text: Eins und mehr")
        try u.schreibe("mappen/Alpha/Erste.notiz/anhaenge/bild.bin", daten: Data(repeating: 9, count: 300))
        try u.schreibe("mappen/Alpha/Erste.notiz/anhaenge/neu.txt", "neu")

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz1: "herein.geaendert"])
        let differenz = try #require(u.zeile(K.notiz1, in: plan)?.differenz)
        #expect(differenz.felder.contains { $0.feld == "text" && $0.alt == "Eins" && $0.neu == "Eins und mehr" })
        #expect(differenz.texte.contains { $0.bezeichnung == "anhaenge/neu.txt" && $0.alt == nil && $0.neu == "neu" })
        #expect(differenz.felder.contains { $0.feld == "anhaenge/bild.bin" })

        let ergebnis = try await u.wendeAn(plan)
        #expect(ergebnis.eingelesen.geaendert == [OrdnerKennung(K.notiz1)])
        let notiz = try #require(u.domaene.zustand.notizen[K.notiz1])
        #expect(notiz.text == "Eins und mehr")
        #expect(notiz.anhaenge["bild.bin"] == Data(repeating: 9, count: 300))
        #expect(notiz.anhaenge["neu.txt"] == Data("neu".utf8))
        let danach = try await u.plane()
        #expect(danach.alleUnveraendert, "\(u.abweichungen(danach))")
    }

    @Test("Außen neu angelegt, mit und ohne Kennung: Die App vergibt die fehlende, sie wird zurückgeschrieben",
          arguments: AblageArt.allCases)
    func aussenNeu(art: AblageArt) async throws {
        let u = try TestUmgebung(art)
        defer { u.aufraeumen() }
        try await u.schreibe()
        let mitKennung = K.k(31)
        try u.schreibe("ohne-mappe/Neu.notiz/notiz.yaml", "kennung: \(mitKennung)\ntitel: Neu\ntext: Hallo\n")
        let ohnePfad = "mappen/Beta/Ohne.notiz/notiz.yaml"
        try u.schreibe(ohnePfad, "titel: Ohne Kennung\ntext: Hi\nsiehe:\n- kennung: \(mitKennung)\n")
        let vorlaeufig = OrdnerKennung.vorlaeufig(fuer: ohnePfad)

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [mitKennung: "herein.neu", vorlaeufig.text: "herein.neu"])
        #expect(plan.zeile(vorlaeufig)?.ohneKennung == true)

        let ergebnis = try await u.wendeAn(plan)
        #expect(ergebnis.eingelesen.neu.count == 2)
        let vergeben = try #require(ergebnis.eingelesen.vergebeneKennungen[vorlaeufig])
        let neu = try #require(u.domaene.zustand.notizen[vergeben.text])
        #expect(neu.mappe == K.mappeB)
        #expect(neu.siehe == [mitKennung])
        #expect(u.domaene.zustand.notizen[mitKennung]?.text == "Hallo")

        let geschrieben = try #require(u.text("mappen/Beta/Ohne Kennung.notiz/notiz.yaml"))
        #expect(geschrieben.contains("kennung: \(vergeben.text)"))
        #expect(try !u.pfade().contains(ohnePfad), "alte Datei ohne Kennung ist weggeräumt")
        #expect(try u.pfade().contains { $0.hasPrefix(".papierkorb/") && $0.hasSuffix(ohnePfad) })
        let danach = try await u.plane()
        #expect(danach.alleUnveraendert, "\(u.abweichungen(danach))")
    }

    @Test("Außen in eine andere Mappe verschoben: herein.verschoben, Lage übernommen", arguments: AblageArt.allCases)
    func aussenVerschoben(art: AblageArt) async throws {
        let u = try TestUmgebung(art)
        defer { u.aufraeumen() }
        try await u.schreibe()
        try u.verschiebe("mappen/Alpha/Zweite.notiz", "mappen/Beta/Zweite.notiz")

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz2: "herein.verschoben"])
        #expect(u.zeile(K.notiz2, in: plan)?.differenz?.felder.first?.feld == "Lage")

        let ergebnis = try await u.wendeAn(plan)
        #expect(ergebnis.eingelesen.verschoben == [OrdnerKennung(K.notiz2)])
        #expect(u.domaene.zustand.notizen[K.notiz2]?.mappe == K.mappeB)
        let danach = try await u.plane()
        #expect(danach.alleUnveraendert, "\(u.abweichungen(danach))")
    }

    @Test("Außen umbenannt, Inhalt gleich: Die App schreibt an ihren Pfad und verschiebt statt zu kopieren",
          arguments: AblageArt.allCases)
    func aussenUmbenannt(art: AblageArt) async throws {
        let u = try TestUmgebung(art)
        defer { u.aufraeumen() }
        try await u.schreibe()
        try u.verschiebe("ohne-mappe/Dritte.notiz", "ohne-mappe/Umbenannt.notiz")

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz3: "hinaus.umbenennen"])
        let ergebnis = try await u.schreibe()
        #expect(ergebnis.verschoben == [OrdnerVerschiebung(von: "ohne-mappe/Umbenannt.notiz/notiz.yaml", nach: Self.n3)])
        #expect(ergebnis.geschrieben.isEmpty)
        #expect(ergebnis.papierkorb == nil)
        #expect(try !u.pfade().contains { $0.contains("Umbenannt") })
        if art == .ordner {
            #expect(!FileManager.default.fileExists(atPath: u.ordnerURL.appending(path: "ohne-mappe/Umbenannt.notiz").path),
                    "leerer Ordner aufgeräumt")
        }
        #expect(try await u.plane().alleUnveraendert)
    }

    @Test("Außen nur die Lesehilfe geändert: nicht übernommen, die App schreibt ihre Fassung zurück",
          arguments: AblageArt.allCases)
    func nichtUebernommen(art: AblageArt) async throws {
        let u = try TestUmgebung(art)
        defer { u.aufraeumen() }
        try await u.schreibe()
        try u.ersetze(Self.n1, "titel: Zweite", "titel: Falscher Titel")

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz1: "nichtUebernommen"])
        let ergebnis = try await u.schreibe()
        #expect(ergebnis.geschrieben == [Self.n1])
        #expect(u.text(Self.n1)?.contains("titel: Zweite") == true)
        #expect(try await u.plane().alleUnveraendert)
    }

    // MARK: Löschen

    @Test("Außen gelöscht: ohne Entscheidung unangetastet; In der App löschen bzw. Wieder hinausschreiben",
          arguments: AblageArt.allCases, [nil, OrdnerEntscheidung.inAppLoeschen, .wiederHinausschreiben])
    func aussenGeloescht(art: AblageArt, entscheidung: OrdnerEntscheidung?) async throws {
        let u = try TestUmgebung(art)
        defer { u.aufraeumen() }
        try await u.schreibe()
        try u.entferne("ohne-mappe/Dritte.notiz")
        try u.entferne("mappen/Alpha/Zweite.notiz")

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz2: "aussenGeloescht", K.notiz3: "aussenGeloescht"])
        #expect(plan.loeschWarnung == nil)
        // Notiz 1 verweist auf Notiz 2: Das zeigt die Zeile vor dem Löschen.
        #expect(u.zeile(K.notiz2, in: plan)?.verwendetIn == [OrdnerVerwendung(objekt: OrdnerKennung(K.notiz1), art: TestArt.notiz, anzahl: 1)])
        #expect(OrdnerEntscheidung.moeglich(fuer: try #require(u.zeile(K.notiz3, in: plan)), in: plan)
                == [.inAppLoeschen, .wiederHinausschreiben])

        let je = entscheidung.map { [OrdnerKennung(K.notiz3): $0] } ?? [:]
        let ergebnis = try await u.wendeAn(plan, entscheidungen: OrdnerEntscheidungen(je))
        switch entscheidung {
        case nil:
            #expect(ergebnis.offeneLoeschungen == 2)
            #expect(u.domaene.zustand.notizen[K.notiz3] != nil)
            #expect(u.text(Self.n3) == nil)
            #expect(ergebnis.hinaus.unangetastetNachGrund[.aussenGeloescht] == 2)
            let danach = try await u.plane()
            #expect(u.einordnung(K.notiz3, in: danach) == .aussenGeloescht(appGeaendert: false), "Stand bleibt erhalten")
        case .inAppLoeschen?:
            #expect(ergebnis.eingelesen.geloescht == [OrdnerKennung(K.notiz3)])
            #expect(u.domaene.zustand.notizen[K.notiz3] == nil)
            let danach = try await u.plane()
            #expect(u.abweichungen(danach) == [K.notiz2: "aussenGeloescht"])
        case .wiederHinausschreiben?:
            #expect(u.text(Self.n3)?.contains("text: Drei") == true)
            let danach = try await u.plane()
            #expect(u.abweichungen(danach) == [K.notiz2: "aussenGeloescht"])
        default:
            Issue.record("unerwartet")
        }
    }

    @Test("In der App gelöscht: Im Ordner entfernen legt alle Dateien in den Papierkorb; Wieder einlesen legt neu an",
          arguments: AblageArt.allCases, [OrdnerEntscheidung.imOrdnerEntfernen, .wiederEinlesen])
    func inAppGeloescht(art: AblageArt, entscheidung: OrdnerEntscheidung) async throws {
        let u = try TestUmgebung(art)
        defer { u.aufraeumen() }
        try await u.schreibe()
        u.domaene.zustand.notizen[K.notiz1] = nil

        let plan = try await u.plane()
        #expect(u.einordnung(K.notiz1, in: plan) == .inAppGeloescht(ordnerGeaendert: false))
        let ergebnis = try await u.wendeAn(plan, entscheidungen: OrdnerEntscheidungen([OrdnerKennung(K.notiz1): entscheidung]))

        if entscheidung == .imOrdnerEntfernen {
            #expect(ergebnis.hinaus.imOrdnerEntfernt.count == 3)
            let korb = try #require(ergebnis.hinaus.papierkorb)
            #expect(korb.wholeMatch(of: #/\.papierkorb/\d{4}-\d{2}-\d{2}_\d{6}/#) != nil)
            let pfade = try u.pfade()
            #expect(!pfade.contains { $0.hasPrefix("mappen/Alpha/Erste.notiz") })
            #expect(pfade.contains(korb + "/" + Self.bild))
            #expect(u.daten(korb + "/" + Self.bild) == Data(repeating: 7, count: 200))
            #expect(ergebnis.hinweise.contains { $0.contains("Papierkorb") })
        } else {
            let notiz = try #require(u.domaene.zustand.notizen[K.notiz1])
            #expect(notiz.anhaenge["bild.bin"] == Data(repeating: 7, count: 200))
            #expect(notiz.mappe == K.mappeA)
        }
        let danach = try await u.plane()
        #expect(danach.alleUnveraendert, "\(u.abweichungen(danach))")
    }

    @Test("Massenlöschung: Warnung; In der App löschen nur mit ausdrücklicher Bestätigung", arguments: AblageArt.allCases)
    func massenLoeschung(art: AblageArt) async throws {
        var zustand = TestZustand()
        for n in 1...6 { zustand.notizen[K.k(100 + n)] = TestNotiz(titel: "N\(n)", text: "\(n)") }
        let u = try TestUmgebung(art, zustand, konfiguration: .init(mindestLoeschungen: 3))
        defer { u.aufraeumen() }
        try await u.schreibe()
        for n in 1...4 { try u.entferne("ohne-mappe/N\(n).notiz") }

        let plan = try await u.plane()
        #expect(plan.loeschWarnung?.contains("4 von 6") == true)
        var je: [OrdnerKennung: OrdnerEntscheidung] = [:]
        for n in 1...4 { je[OrdnerKennung(K.k(100 + n))] = .inAppLoeschen }

        await #expect(throws: OrdnerAbgleichFehler.loeschungNichtBestaetigt(anzahl: 4)) {
            try await u.wendeAn(plan, entscheidungen: OrdnerEntscheidungen(je))
        }
        #expect(u.domaene.zustand.notizen.count == 6)

        let ergebnis = try await u.wendeAn(plan, entscheidungen: OrdnerEntscheidungen(je, massenLoeschungBestaetigt: true))
        #expect(ergebnis.eingelesen.geloescht.count == 4)
        #expect(u.domaene.zustand.notizen.count == 2)
    }

    @Test("Ordner geleert: Neubeginn — Stand verworfen, alles neu hinaus, danach unverändert", arguments: AblageArt.allCases)
    func neubeginn(art: AblageArt) async throws {
        let u = try TestUmgebung(art)
        defer { u.aufraeumen() }
        try await u.schreibe()
        for pfad in ["mappen", "ohne-mappe", Self.worte] { try u.entferne(pfad) }

        let plan = try await u.plane()
        #expect(plan.standVerworfen != nil)
        #expect(plan.loeschWarnung == nil)
        #expect(plan.zeilen.allSatisfy { $0.einordnung == .hinaus(.neu) })
        let ergebnis = try await u.schreibe()
        #expect(ergebnis.geschrieben.count == 8)
        #expect(ergebnis.hinweise.contains(OrdnerAbgleichEngine<TestDomaene>.standBeiseiteHinweis))
        #expect(u.standStore.beiseitegelegte(fuer: u.ablage.standSchluessel).count == 1)
        #expect(try await u.plane().alleUnveraendert)
    }

    // MARK: Konflikt

    @Test("Konflikt: ohne Entscheidung unberührt; App behalten sichert die Ordnerfassung; Ordner übernehmen liest ein",
          arguments: AblageArt.allCases, [nil, OrdnerEntscheidung.appBehalten, .ordnerUebernehmen])
    func konflikt(art: AblageArt, entscheidung: OrdnerEntscheidung?) async throws {
        let u = try TestUmgebung(art)
        defer { u.aufraeumen() }
        try await u.schreibe()
        try u.ersetze(Self.n1, "text: Eins", "text: Ordner")
        u.domaene.zustand.notizen[K.notiz1]?.text = "App"

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz1: "konflikt"])
        #expect(u.zeile(K.notiz1, in: plan)?.differenz?.felder.contains { $0.feld == "text" && $0.alt == "App" && $0.neu == "Ordner" } == true)

        let je = entscheidung.map { [OrdnerKennung(K.notiz1): $0] } ?? [:]
        let ergebnis = try await u.wendeAn(plan, entscheidungen: OrdnerEntscheidungen(je))
        switch entscheidung {
        case nil:
            #expect(ergebnis.offeneKonflikte == 1)
            #expect(u.text(Self.n1)?.contains("text: Ordner") == true)
            #expect(u.domaene.zustand.notizen[K.notiz1]?.text == "App")
            #expect(u.einordnung(K.notiz1, in: try await u.plane()) == .konflikt)
        case .appBehalten?:
            #expect(u.text(Self.n1)?.contains("text: App") == true)
            #expect(ergebnis.hinaus.gesichert == [Self.n1])
            let korb = try #require(ergebnis.hinaus.papierkorb)
            #expect(u.text(korb + "/" + Self.n1)?.contains("text: Ordner") == true)
            #expect(try await u.plane().alleUnveraendert)
        case .ordnerUebernehmen?:
            #expect(u.domaene.zustand.notizen[K.notiz1]?.text == "Ordner")
            #expect(ergebnis.eingelesen.geaendert == [OrdnerKennung(K.notiz1)])
            #expect(try await u.plane().alleUnveraendert)
        default:
            Issue.record("unerwartet")
        }
    }

    // MARK: Gemeinsame Datei (E6)

    @Test("Mehrere Objekte in einer Datei: nur das geänderte kommt herein", arguments: AblageArt.allCases)
    func gemeinsameDatei_herein(art: AblageArt) async throws {
        let u = try TestUmgebung(art)
        defer { u.aufraeumen() }
        try await u.schreibe()
        try u.ersetze(Self.worte, "name: rot", "name: grün")

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.wortA: "herein.geaendert"])
        try await u.wendeAn(plan)
        #expect(u.domaene.zustand.schlagworte == [K.wortA: "grün", K.wortB: "blau"])
        #expect(try await u.plane().alleUnveraendert)
    }

    @Test("Mehrere Objekte in einer Datei: Ein Konflikt hält die ganze Datei fest, das andere Objekt gilt als blockiert",
          arguments: AblageArt.allCases)
    func gemeinsameDatei_blockiert(art: AblageArt) async throws {
        let u = try TestUmgebung(art)
        defer { u.aufraeumen() }
        try await u.schreibe()
        try u.ersetze(Self.worte, "name: rot", "name: grün")
        u.domaene.zustand.schlagworte[K.wortA] = "gelb"
        u.domaene.zustand.schlagworte[K.wortB] = "schwarz"

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.wortA: "konflikt", K.wortB: "hinaus.geaendert"])
        let vorher = u.text(Self.worte)
        let ergebnis = try await u.schreibe()
        #expect(u.text(Self.worte) == vorher)
        #expect(ergebnis.hinweise.contains { $0.contains("nicht vollständig geschrieben") }, "\(ergebnis.hinweise)")
        let danach = try await u.plane()
        #expect(u.abweichungen(danach) == [K.wortA: "konflikt", K.wortB: "hinaus.geaendert"], "Stand von B bleibt")

        // App behalten: Die Datei wird mit beiden Fassungen der App geschrieben.
        try await u.wendeAn(danach, entscheidungen: OrdnerEntscheidungen([OrdnerKennung(K.wortA): .appBehalten]))
        #expect(u.text(Self.worte)?.contains("gelb") == true)
        #expect(u.text(Self.worte)?.contains("schwarz") == true)
        #expect(try await u.plane().alleUnveraendert)
    }

    // MARK: Fehlerhaftes und Schutz

    @Test("Fehlerhafte Datei: abgelehnt statt gelöscht, nie überschrieben — mit und ohne lesbare Kennung",
          arguments: AblageArt.allCases, [true, false])
    func fehlerhafteDatei(art: AblageArt, mitKennung: Bool) async throws {
        let u = try TestUmgebung(art)
        defer { u.aufraeumen() }
        try await u.schreibe()
        let kaputt = (mitKennung ? "kennung: \(K.notiz1)\n" : "") + "titel: [kaputt\n"
        try u.schreibe(Self.n1, kaputt)

        let plan = try await u.plane()
        #expect(u.abweichungen(plan) == [K.notiz1: "abgelehnt"])
        let ergebnis = try await u.schreibe()
        #expect(u.text(Self.n1) == kaputt)
        #expect(u.daten(Self.bild) != nil, "Anhänge der abgelehnten Notiz bleiben liegen")
        #expect(ergebnis.unangetastetNachGrund[.abgelehnt] == 1)
        #expect(ergebnis.geschrieben.isEmpty)
    }

    @Test("Verweis ins Leere und auf eine nicht gewählte neue Notiz: abgelehnt bzw. übersprungen", arguments: AblageArt.allCases)
    func verweise(art: AblageArt) async throws {
        let u = try TestUmgebung(art)
        defer { u.aufraeumen() }
        try await u.schreibe()
        let x = K.k(41), y = K.k(42), leer = K.k(99)
        try u.schreibe("ohne-mappe/X.notiz/notiz.yaml", "kennung: \(x)\ntitel: X\ntext: x\nsiehe:\n- kennung: \(y)\n")
        try u.schreibe("ohne-mappe/Y.notiz/notiz.yaml", "kennung: \(y)\ntitel: Y\ntext: y\n")
        try u.schreibe("ohne-mappe/L.notiz/notiz.yaml", "kennung: \(K.k(43))\ntitel: L\ntext: l\nsiehe:\n- kennung: \(leer)\n")

        let plan = try await u.plane()
        guard case .abgelehnt(let grund)? = u.einordnung(K.k(43), in: plan) else {
            Issue.record("Verweis ins Leere nicht abgelehnt")
            return
        }
        #expect(grund.contains("das es weder im Ordner noch in der App gibt"))

        let ergebnis = try await u.wendeAn(plan, auswahl: [OrdnerKennung(x)])
        #expect(ergebnis.eingelesen.uebersprungen.map(\.kennung) == [OrdnerKennung(x)])
        // R17: derselbe Grund, den die Vorschau an der Zeile zeigt.
        #expect(ergebnis.eingelesen.uebersprungen.first?.grund == "Wird nicht übernommen, solange Notiz „Y“ nicht übernommen wird (siehe).")
        #expect(u.domaene.zustand.notizen[x] == nil)
        #expect(u.text("ohne-mappe/X.notiz/notiz.yaml") != nil, "nicht übernommen, nicht entfernt")
    }

    @Test("Plan veraltet: Ändert sich der Ordner nach der Vorschau, wird nichts angewendet", arguments: AblageArt.allCases)
    func planVeraltet(art: AblageArt) async throws {
        let u = try TestUmgebung(art)
        defer { u.aufraeumen() }
        try await u.schreibe()
        try u.ersetze(Self.n1, "text: Eins", "text: Eins!")
        let plan = try await u.plane()
        try u.ersetze(Self.n2, "titel: Zweite", "titel: Zweite!")

        await #expect(throws: OrdnerAbgleichFehler.planVeraltet) { try await u.wendeAn(plan) }
        #expect(u.domaene.zustand.notizen[K.notiz1]?.text == "Eins")
    }

    @Test("Einlesen scheitert: Bestand und Ordner unverändert, verständlicher Fehler", arguments: AblageArt.allCases)
    func einlesenScheitert(art: AblageArt) async throws {
        let u = try TestUmgebung(art)
        defer { u.aufraeumen() }
        try await u.schreibe()
        try u.ersetze(Self.n1, "text: Eins", "text: Eins!")
        let vorher = u.domaene.zustand
        u.domaene.scheitertBeimEinlesen = true

        let plan = try await u.plane()
        await #expect(throws: OrdnerAbgleichFehler.einlesenFehlgeschlagen("Absichtlich gescheitert.")) { try await u.wendeAn(plan) }
        #expect(u.domaene.zustand == vorher)
        #expect(u.text(Self.n1)?.contains("text: Eins!") == true)
        #expect(OrdnerAbgleichFehler.einlesenFehlgeschlagen("x").errorDescription?.contains("unverändert") == true)
    }

    @Test("Zu neue Formatversion im Manifest bricht ab", arguments: AblageArt.allCases)
    func formatVersionZuNeu(art: AblageArt) async throws {
        let u = try TestUmgebung(art)
        defer { u.aufraeumen() }
        try await u.schreibe()
        try u.schreibe("ordner.yaml", "formatVersion: 9\n")
        await #expect(throws: OrdnerAbgleichFehler.formatVersionZuNeu(gefunden: 9, unterstuetzt: 1)) { try await u.plane() }
    }

    @Test("Fortschritt: Bestand, Ordner, Schreiben mit Zählern")
    func fortschritt() async throws {
        let u = try TestUmgebung(.speicher)
        defer { u.aufraeumen() }
        let sammler = FortschrittSammler()
        _ = try await u.engine.schreibe(in: u.ablage) { sammler.merke($0) }
        let meldungen = sammler.meldungen
        #expect(meldungen.first?.abschnitt == .bestand)
        #expect(meldungen.contains { $0.abschnitt == .ordner })
        #expect(meldungen.last == OrdnerFortschritt(abschnitt: .schreiben, erledigt: 9, gesamt: 9))
    }
}

import Synchronization

nonisolated final class FortschrittSammler: Sendable {
    private let liste = Mutex<[OrdnerFortschritt]>([])
    func merke(_ f: OrdnerFortschritt) { liste.withLock { $0.append(f) } }
    var meldungen: [OrdnerFortschritt] { liste.withLock { $0 } }
}
