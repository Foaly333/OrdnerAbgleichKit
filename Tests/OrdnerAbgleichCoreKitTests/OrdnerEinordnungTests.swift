//
//  OrdnerEinordnungTests.swift
//  OrdnerAbgleichCoreKitTests
//
//  Dreiwegevergleich als Tabelle, Massenlösch-Schwelle, Entscheidungen.
//  Übernommen aus der Vorlage (MaterialOrganizer), ohne deren Sonderfälle.
//

import Foundation
import Testing
@testable import OrdnerAbgleichCoreKit

nonisolated struct OrdnerEinordnungsFall: Sendable, CustomTestStringConvertible {
    var name: String
    var app: String?
    var ordner: String?
    var stand: String?
    var pfadGleich = true
    var erwartet: OrdnerEinordnung?
    var testDescription: String { name }

    static func paar(_ text: String?) -> OrdnerSignaturPaar? {
        guard let text else { return nil }
        let teile = text.split(separator: "/").map(String.init)
        return OrdnerSignaturPaar(alles: teile[0], lesbar: teile[1])
    }
}

@Suite("Einordnung")
struct OrdnerEinordnungTests {

    private typealias F = OrdnerEinordnungsFall

    nonisolated static let faelle: [OrdnerEinordnungsFall] = [
        // Mit Stand
        F(name: "unverändert", app: "1/1", ordner: "1/1", stand: "1/1", erwartet: .unveraendert),
        F(name: "nur in der App geändert", app: "2/2", ordner: "1/1", stand: "1/1", erwartet: .hinaus(.geaendert)),
        F(name: "in der App nur Nichtgelesenes geändert", app: "2/1", ordner: "1/1", stand: "1/1", erwartet: .hinaus(.geaendert)),
        F(name: "nur im Ordner geändert", app: "1/1", ordner: "2/2", stand: "1/1", erwartet: .herein(.geaendert)),
        F(name: "beidseitig verschieden geändert", app: "2/2", ordner: "3/3", stand: "1/1", erwartet: .konflikt),
        F(name: "beidseitig gleich geändert", app: "2/2", ordner: "2/2", stand: "1/1", erwartet: .unveraendert),
        F(name: "beidseitig, lesbar gleich", app: "2/2", ordner: "3/2", stand: "1/1", erwartet: .hinaus(.geaendert)),
        F(name: "außen nur Nichtgelesenes geändert", app: "1/1", ordner: "2/1", stand: "1/1", erwartet: .nichtUebernommen),
        F(name: "außen gelöscht", app: "1/1", stand: "1/1", erwartet: .aussenGeloescht(appGeaendert: false)),
        F(name: "außen gelöscht, in der App geändert", app: "2/2", stand: "1/1", erwartet: .aussenGeloescht(appGeaendert: true)),
        F(name: "in der App gelöscht", ordner: "1/1", stand: "1/1", erwartet: .inAppGeloescht(ordnerGeaendert: false)),
        F(name: "in der App gelöscht, im Ordner geändert", ordner: "2/2", stand: "1/1",
          erwartet: .inAppGeloescht(ordnerGeaendert: true)),
        F(name: "außen umbenannt", app: "1/1", ordner: "1/1", stand: "1/1", pfadGleich: false, erwartet: .hinaus(.umbenennen)),
        F(name: "beidseitig gelöscht", stand: "1/1", erwartet: nil),
        // Ohne Stand (bzw. ohne Eintrag im Stand)
        F(name: "ohne Stand gleich", app: "1/1", ordner: "1/1", erwartet: .unveraendert),
        F(name: "ohne Stand nur in der App", app: "1/1", erwartet: .hinaus(.neu)),
        F(name: "ohne Stand nur im Ordner", ordner: "1/1", erwartet: .herein(.neu)),
        F(name: "ohne Stand verschieden", app: "1/1", ordner: "2/2", erwartet: .konflikt),
        F(name: "ohne Stand nur Nichtgelesenes verschieden", app: "1/1", ordner: "2/1", erwartet: .nichtUebernommen),
        F(name: "ohne Stand umbenannt", app: "1/1", ordner: "1/1", pfadGleich: false, erwartet: .hinaus(.umbenennen)),
        F(name: "nirgends", erwartet: nil),
    ]

    @Test("Tabelle mit und ohne Stand", arguments: faelle)
    func tabelle(fall: OrdnerEinordnungsFall) {
        let ergebnis = OrdnerEinordner.entscheide(
            app: F.paar(fall.app), ordner: F.paar(fall.ordner), stand: F.paar(fall.stand), pfadGleich: fall.pfadGleich)
        #expect(ergebnis == fall.erwartet)
    }

    @Test("Schwelle der Massenlösch-Warnung", arguments: [
        (19, 20, false), (20, 39, true), (20, 40, false), (26, 27, true), (100, 1_000, false), (0, 0, false),
    ])
    func loeschWarnung_schwelle(n: Int, m: Int, erwartet: Bool) {
        #expect((OrdnerNeubeginn.loeschWarnung(aussenGeloescht: n, bekannt: m) != nil) == erwartet)
    }

    @Test("Leer heißt ohne Objekt des Bestands; Dateien ohne Objekt zählen nicht, Abgelehntes und Unzugeordnetes schon")
    func ordnerIstLeer_regeln() {
        let bestand: (OrdnerArt) -> Bool = { $0 != .datei }
        var gelesen = OrdnerLeseErgebnis<Int>()
        #expect(OrdnerNeubeginn.ordnerIstLeer(gelesen, istBestandsobjekt: bestand))
        gelesen.objekte[.datei("a.txt")] = OrdnerObjekt(kennung: .datei("a.txt"), art: .datei, titel: "a.txt", pfad: "a.txt",
                                                        dokument: 0, dateien: [:])
        #expect(OrdnerNeubeginn.ordnerIstLeer(gelesen, istBestandsobjekt: bestand))
        var mitAbgelehntem = gelesen
        mitAbgelehntem.abgelehnt = [OrdnerAbgelehnt(pfad: "x.yaml", grund: "kaputt")]
        #expect(!OrdnerNeubeginn.ordnerIstLeer(mitAbgelehntem, istBestandsobjekt: bestand))
        var mitUnzugeordnetem = gelesen
        mitUnzugeordnetem.nichtZugeordnet = ["fremd.txt"]
        #expect(!OrdnerNeubeginn.ordnerIstLeer(mitUnzugeordnetem, istBestandsobjekt: bestand))
        gelesen.objekte[.uuid(UUID())] = OrdnerObjekt(kennung: .uuid(UUID()), art: "notiz", titel: "n", pfad: "n.yaml",
                                                      dokument: 0, dateien: [:])
        #expect(!OrdnerNeubeginn.ordnerIstLeer(gelesen, istBestandsobjekt: bestand))
    }

    @Test("Mögliche Entscheidungen je Einordnung; Dateien ohne Objekt löscht die App nie im Bestand")
    func moeglicheEntscheidungen() {
        func zeile(_ einordnung: OrdnerEinordnung) -> OrdnerPlanZeile {
            OrdnerPlanZeile(kennung: OrdnerKennung("k"), art: "notiz", titel: "t", einordnung: einordnung)
        }
        #expect(OrdnerEntscheidung.moeglich(fuer: zeile(.konflikt), istBestandsobjekt: true) == [.appBehalten, .ordnerUebernehmen])
        #expect(OrdnerEntscheidung.moeglich(fuer: zeile(.aussenGeloescht(appGeaendert: false)), istBestandsobjekt: true)
                == [.inAppLoeschen, .wiederHinausschreiben])
        #expect(OrdnerEntscheidung.moeglich(fuer: zeile(.aussenGeloescht(appGeaendert: false)), istBestandsobjekt: false)
                == [.wiederHinausschreiben])
        #expect(OrdnerEntscheidung.moeglich(fuer: zeile(.inAppGeloescht(ordnerGeaendert: true)), istBestandsobjekt: true)
                == [.imOrdnerEntfernen, .wiederEinlesen])
        #expect(OrdnerEntscheidung.moeglich(fuer: zeile(.herein(.neu)), istBestandsobjekt: true).isEmpty)

        let plan = OrdnerAbgleichPlan(zeilen: [zeile(.konflikt)])
        let entscheidungen = OrdnerEntscheidungen([OrdnerKennung("k"): .inAppLoeschen, OrdnerKennung("x"): .appBehalten])
        #expect(entscheidungen.gueltig(fuer: plan).isEmpty, "nur, was die Zeile anbietet")
        #expect(OrdnerEntscheidung.imOrdnerEntfernen.erklaerung(papierkorb: ".papierkorb").contains(".papierkorb/"))
    }

    @Test("Papierkorb-Unterordner je Lauf: Name mit Datum und Uhrzeit")
    func papierkorbLauf() {
        let name = OrdnerAbgleichKonfiguration().papierkorbLauf(Date(timeIntervalSince1970: 1_800_000_000))
        #expect(name.wholeMatch(of: #/\.papierkorb/\d{4}-\d{2}-\d{2}_\d{6}/#) != nil)
    }
}
