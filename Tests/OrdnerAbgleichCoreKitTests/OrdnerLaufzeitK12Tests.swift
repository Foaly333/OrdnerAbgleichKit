//
//  OrdnerLaufzeitK12Tests.swift
//  OrdnerAbgleichCoreKitTests
//
//  Laufzeit bei großem Bestand (Vorhaben `2026-12-kit-kern`, K12): Die Testdomäne mit
//  5.000 Notizen in 50 Mappen, Verweisen und geteilten Bildern wird geschrieben, geplant,
//  außen geändert und angewendet. Die Dauer je Phase steht als Hinweis im Testprotokoll
//  (`OrdnerMessSammler.bericht`); geprüft wird nur eine großzügige Obergrenze und dass
//  keine Phase quadratisch wächst (doppelter Bestand → höchstens gut das Vierfache).
//

import Foundation
import Testing
@testable import OrdnerAbgleichCoreKit
@testable import OrdnerAbgleichTestHilfen

@Suite("Laufzeit K12: großer Bestand")
@MainActor
struct OrdnerLaufzeitK12Tests {

    /// `mappen` × `jeMappe` Notizen; jede verweist auf ihre Vorgängerin, jede zehnte trägt
    /// ein geteiltes Bild.
    static func zustand(mappen: Int, jeMappe: Int) -> TestZustand {
        var z = TestZustand()
        let bilder = (0..<5).map { Data(repeating: UInt8($0), count: 300) }
        var vorige: String?
        for m in 0..<mappen {
            let mappe = K.k(100_000 + m)
            z.mappen[mappe] = TestMappe(titel: "Mappe \(m)")
            for n in 0..<jeMappe {
                let kennung = K.k(200_000 + m * jeMappe + n)
                var notiz = TestNotiz(titel: "Notiz \(m)-\(n)", text: "Zeile eins\nZeile zwei mit Text \(n)\n",
                                      mappe: mappe)
                if let vorige { notiz.siehe = [vorige] }
                if n % 10 == 0 { notiz.bilder = [bilder[n % bilder.count]] }
                z.notizen[kennung] = notiz
                vorige = kennung
            }
        }
        for w in 0..<50 { z.schlagworte[K.k(900_000 + w)] = "Wort \(w)" }
        return z
    }

    struct Lauf {
        var schreiben: Double = 0
        var planenLeer: Double = 0
        var planen: Double = 0
        var anwenden: Double = 0
        var phasen: String = ""
    }

    private func messe(mappen: Int, jeMappe: Int) async throws -> Lauf {
        let u = try TestUmgebung(.ordner, Self.zustand(mappen: mappen, jeMappe: jeMappe))
        defer { u.aufraeumen() }
        let sammler = OrdnerMessSammler()
        u.engine.messung = sammler.melder
        let uhr = ContinuousClock()
        var lauf = Lauf()
        func sekunden(_ d: Duration) -> Double { OrdnerMesswert(phase: "", dauer: d).sekunden }

        lauf.schreiben = sekunden(try await uhr.measure { try await u.schreibe() })
        var leer: OrdnerAbgleichPlan?
        lauf.planenLeer = sekunden(try await uhr.measure { leer = try await u.plane() })
        #expect(leer?.alleUnveraendert == true)

        // Außen: eine Notiz geändert, eine Mappe umbenannt (Titel), eine Notiz gelöscht.
        let erste = "mappen/Mappe 0/Notiz 0-1.notiz/notiz.yaml"
        try u.ersetze(erste, "Zeile eins", "Zeile EINS")
        try u.entferne("mappen/Mappe 1/Notiz 1-2.notiz")
        sammler.leere()
        var plan: OrdnerAbgleichPlan?
        lauf.planen = sekunden(try await uhr.measure { plan = try await u.plane() })
        let p = try #require(plan)
        let geloescht = OrdnerKennung(K.k(200_000 + jeMappe + 2))
        lauf.anwenden = sekunden(try await uhr.measure {
            try await u.wendeAn(p, entscheidungen: OrdnerEntscheidungen([geloescht: .inAppLoeschen]))
        })
        lauf.phasen = sammler.bericht
        #expect(try await u.plane().alleUnveraendert)
        return lauf
    }

    @Test("5.000 Notizen: Schreiben, Planen und Anwenden in wenigen Sekunden, lineares Wachstum")
    func grosserBestand() async throws {
        let klein = try await messe(mappen: 25, jeMappe: 100)
        let gross = try await messe(mappen: 50, jeMappe: 100)
        print("""
            [K12] 2.500 Notizen: schreiben \(klein.schreiben) s, planen (leer) \(klein.planenLeer) s, \
            planen \(klein.planen) s, anwenden \(klein.anwenden) s
            [K12] 5.000 Notizen: schreiben \(gross.schreiben) s, planen (leer) \(gross.planenLeer) s, \
            planen \(gross.planen) s, anwenden \(gross.anwenden) s
            [K12] Phasen (5.000, Planen nach Änderung und Anwenden):
            \(gross.phasen)
            """)
        // Großzügige Obergrenzen (Debug-Build, langsame Rechner): kein Lauf über 60 s.
        #expect(gross.planen < 60)
        #expect(gross.anwenden < 60)
        // Lineares Verhalten: doppelter Bestand höchstens gut das Vierfache (Puffer für Rauschen).
        #expect(gross.planen < max(klein.planen * 4.5, 2))
        #expect(gross.anwenden < max(klein.anwenden * 4.5, 2))
    }
}
