//
//  OrdnerYAMLUndDifferenzK10Tests.swift
//  OrdnerAbgleichCoreKitTests
//
//  YAML-Hülle (Emoji außerhalb der BMP als Zeichen, mehrdeutige Texte gequotet) und
//  Standard-Differenz mit lesbarer Darstellung je Feld — Vorhaben `2026-12-kit-kern`, K10.
//

import Foundation
import Testing
import Yams
@testable import OrdnerAbgleichCoreKit
@testable import OrdnerAbgleichTestHilfen

@Suite("YAML-Hülle K10")
struct OrdnerYAMLK10Tests {

    struct Dokument: Codable, Equatable {
        var titel: String
        var icon: [String: String]
        var werte: [String]
    }

    static let mehrdeutig = ["00:00", "12:30", "1:30", "12:30:15", "yes", "no", "on", "off", "y", "n", "Y", "No",
                             "true", "False", "~", "null", "NULL", "", "1_000", "0x1f", "0o17", "0b101", "017",
                             "12", "-3", "+4", "1.5", ".5", "1e3", "1.5e-3", ".inf", "-.Inf", ".nan", "2026-12-22",
                             "2026-12-22T10:00:00Z", "<<", "="]

    @Test("Emoji außerhalb der BMP stehen als Zeichen, nicht escaped; der Rundlauf bleibt gleich")
    func emojiAlsZeichen() throws {
        let dokument = Dokument(titel: "👥 Mit Freunden", icon: ["emoji": "💪"], werte: ["🩺", "☀️ sonnig", "a👥b👥"])
        let text = try #require(String(data: try OrdnerYAML.kodiere(dokument, fluss: [["emoji"]]), encoding: .utf8))
        #expect(!text.contains("\\U"))
        #expect(text.contains("titel: 👥 Mit Freunden"))
        #expect(text.contains("{emoji: 💪}"))
        #expect(text.contains("a👥b👥"))
        #expect(!text.unicodeScalars.contains { $0.value == 0xE000 || $0.value == 0xE001 })
        #expect(try OrdnerYAML.dekodiere(Dokument.self, aus: Data(text.utf8)) == dokument)
    }

    @Test("Texte, die YAML 1.1/1.2 als Zahl, Wahrheitswert, Uhrzeit, Datum oder null läse, stehen in Anführungszeichen")
    func mehrdeutigeTexteGequotet() throws {
        let dokument = Dokument(titel: "00:00", icon: ["von": "00:00", "bis": "12:30"], werte: Self.mehrdeutig)
        let text = try #require(String(data: try OrdnerYAML.kodiere(dokument), encoding: .utf8))
        #expect(text.contains("titel: '00:00'"))
        for wert in Self.mehrdeutig {
            #expect(text.contains("- '\(wert)'") || text.contains("- \"\(wert)\""), "nicht gequotet: \(wert)\n\(text)")
        }
        #expect(try OrdnerYAML.dekodiere(Dokument.self, aus: Data(text.utf8)) == dokument)
    }

    @Test("Eindeutige Texte bleiben ohne Anführungszeichen")
    func eindeutigBleibtFrei() {
        for text in ["Hallo", "12:30 Uhr", "Mit Freunden", "1.2.3", "yesterday", "Nein", "0815-Lösung", "v1"] {
            #expect(!OrdnerYAML.brauchtAnfuehrungszeichen(text), "\(text)")
        }
        for text in Self.mehrdeutig {
            #expect(OrdnerYAML.brauchtAnfuehrungszeichen(text), "\(text)")
        }
    }

    @Test("serialisiere(_:) für Knotenbäume einer App: Tag str wird bei Bedarf gequotet, andere Tags nicht")
    func serialisiereKnoten() throws {
        let knoten = Node.mapping(Node.Mapping([
            (Node("von", Tag(.str), .plain), Node("00:00", Tag(.str), .plain)),
            (Node("anzahl", Tag(.str), .plain), Node("12", Tag(.int), .plain)),
            (Node("name", Tag(.str), .plain), Node("👥 Mit Freunden", Tag(.str), .plain)),
            (Node("tag", Tag(.str), .plain), Node("2026-12-22", Tag(.timestamp), .plain)),
            (Node("text", Tag(.str), .plain), Node("Zeile 1\nZeile 2 💪", Tag(.str), .literal)),
        ], Tag(.map), .block))
        let text = try OrdnerYAML.serialisiere(knoten)
        #expect(text.contains("von: '00:00'"))
        #expect(text.contains("anzahl: 12\n"))
        #expect(text.contains("name: 👥 Mit Freunden"))
        #expect(text.contains("tag: 2026-12-22\n"))
        #expect(text.contains("Zeile 2 💪"))
        #expect(!text.contains("\\U"))
    }
}

@Suite("Standard-Differenz K10")
struct OrdnerDifferenzK10Tests {

    private func objekt(_ titel: String) -> OrdnerObjekt<TestDokument> {
        OrdnerObjekt(kennung: OrdnerKennung(K.notiz1), art: TestArt.notiz, titel: titel, pfad: "a/notiz.yaml",
                     dokument: .mappe, dateien: [:])
    }

    @Test("Ein Textfeld mit Zeilenumbruch erscheint als Textvergleich, kurze Felder als Feld")
    func langtextAlsText() {
        let alt: OrdnerKanon = .objekt(["notiz": .text("Zeile 1\nZeile 2"), "dauer": .text("30")])
        let neu: OrdnerKanon = .objekt(["notiz": .text("Zeile 1\nZeile 2 neu"), "dauer": .text("45")])
        let d = OrdnerStandardDifferenz.differenz(alt: objekt("T"), neu: objekt("T"), altKanon: alt, neuKanon: neu, titel: [:])
        #expect(d.felder == [OrdnerFeldAenderung(feld: "dauer", alt: "30", neu: "45")])
        #expect(d.texte == [OrdnerTextAenderung(bezeichnung: "notiz", alt: "Zeile 1\nZeile 2", neu: "Zeile 1\nZeile 2 neu")])
    }

    @Test("Die App liefert je Feld einen lesbaren Wert, einen Langtext oder blendet es aus")
    func anzeigeDerApp() {
        let alt: OrdnerKanon = .objekt([
            "zeit": .objekt(["von": .text("1797890400"), "bis": .text("1797919200")]),
            "inhalt": .objekt(["text": .text("a\nb")]),
            "bilder": .liste([.text("h1")]),
        ])
        let neu: OrdnerKanon = .objekt([
            "zeit": .objekt(["von": .text("1797894000"), "bis": .text("1797919200")]),
            "inhalt": .objekt(["text": .text("a\nc")]),
            "bilder": .liste([.text("h1"), .text("h2")]),
        ])
        let d = OrdnerStandardDifferenz.differenz(alt: objekt("T"), neu: objekt("T"), altKanon: alt, neuKanon: neu,
                                                  titel: [:]) { feld, wert in
            switch feld {
            case "zeit":
                guard case .objekt(let f) = wert, case .text(let von)? = f["von"] else { return nil }
                return .wert(von == "1797890400" ? "22:00–06:00" : "23:00–06:00")
            case "inhalt":
                guard case .objekt(let f) = wert, case .text(let text)? = f["text"] else { return nil }
                return .text(text)
            case "bilder":
                return .ausblenden
            default:
                return nil
            }
        }
        #expect(d.felder == [OrdnerFeldAenderung(feld: "zeit", alt: "22:00–06:00", neu: "23:00–06:00")])
        #expect(d.texte == [OrdnerTextAenderung(bezeichnung: "inhalt", alt: "a\nb", neu: "a\nc")])
        #expect(d.listen.isEmpty)
    }
}
