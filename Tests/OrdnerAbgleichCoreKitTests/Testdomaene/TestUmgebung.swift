//
//  TestUmgebung.swift
//  OrdnerAbgleichCoreKitTests
//
//  Engine mit Testdomäne über einem temporären Ordner oder einer Speicher-Ablage;
//  Werkzeuge, um „außen“ Dateien zu ändern.
//

import Foundation
import Testing
import Synchronization
import OrdnerAbgleichCoreKit

nonisolated enum AblageArt: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case ordner
    case speicher
    var testDescription: String { rawValue }
}

/// Feste Kennungen für lesbare Tests.
nonisolated enum K {
    static func k(_ n: Int) -> String { String(format: "00000000-0000-0000-0000-%012d", n) }
    static let mappeA = k(1), mappeB = k(2)
    static let notiz1 = k(11), notiz2 = k(12), notiz3 = k(13)
    static let wortA = k(21), wortB = k(22)

    /// Zwei Mappen, drei Notizen (eine mit Anhängen, einer davon „groß“), zwei Schlagworte.
    static var beispiel: TestZustand {
        var z = TestZustand()
        z.mappen[mappeA] = TestMappe(titel: "Alpha")
        z.mappen[mappeB] = TestMappe(titel: "Beta")
        z.notizen[notiz1] = TestNotiz(titel: "Erste", text: "Eins", mappe: mappeA, siehe: [notiz2],
                                      anhaenge: ["bild.bin": Data(repeating: 7, count: 200), "klein.txt": Data("kurz".utf8)])
        z.notizen[notiz2] = TestNotiz(titel: "Zweite", text: "Zwei\nZeilen", mappe: mappeA)
        z.notizen[notiz3] = TestNotiz(titel: "Dritte", text: "Drei", mappe: nil)
        z.schlagworte[wortA] = "rot"
        z.schlagworte[wortB] = "blau"
        return z
    }
}

@MainActor
final class TestUmgebung {
    let art: AblageArt
    let domaene: TestDomaene
    let engine: OrdnerAbgleichEngine<TestDomaene>
    let standStore: OrdnerAbgleichStandStore
    private let wurzel: URL
    private let speicher: OrdnerSpeicherAblage?

    init(_ art: AblageArt, _ zustand: TestZustand = K.beispiel,
         konfiguration: OrdnerAbgleichKonfiguration = .init(grosseDateiAb: 64)) throws {
        self.art = art
        wurzel = FileManager.default.temporaryDirectory
            .appending(path: "OrdnerAbgleichKitTest-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: wurzel.appending(path: "ordner"), withIntermediateDirectories: true)
        speicher = art == .speicher ? OrdnerSpeicherAblage(name: "test") : nil
        domaene = TestDomaene(zustand, konfiguration: konfiguration)
        standStore = OrdnerAbgleichStandStore(verzeichnis: wurzel.appending(path: "stand"))
        // Jeder Lauf eine Sekunde später: eigene Papierkorb-Unterordner.
        let zeit = Zeitgeber()
        engine = OrdnerAbgleichEngine(domaene: domaene, standStore: standStore, jetzt: { zeit.naechste() })
    }

    func aufraeumen() {
        try? FileManager.default.removeItem(at: wurzel)
    }

    var ordnerURL: URL { wurzel.appending(path: "ordner", directoryHint: .isDirectory) }

    var ablage: any OrdnerAblage {
        speicher ?? OrdnerDateisystemAblage(url: ordnerURL)
    }

    // MARK: Engine

    func plane() async throws -> OrdnerAbgleichPlan {
        try await engine.plane(in: ablage)
    }

    @discardableResult
    func schreibe() async throws -> OrdnerSchreibErgebnis {
        try await engine.schreibe(in: ablage)
    }

    @discardableResult
    func wendeAn(_ plan: OrdnerAbgleichPlan, auswahl: Set<OrdnerKennung>? = nil,
                 entscheidungen: OrdnerEntscheidungen = .keine) async throws -> OrdnerAnwendeErgebnis {
        try await engine.wendeAn(plan: plan, auswahl: auswahl ?? plan.standardAuswahl, entscheidungen: entscheidungen, in: ablage)
    }

    // MARK: Außen

    /// Alle Dateien (relativ, sortiert), auch im Papierkorb.
    func pfade() throws -> [String] {
        if let speicher { return speicher.dateien.keys.sorted() }
        guard let aufzaehlung = FileManager.default.enumerator(at: ordnerURL, includingPropertiesForKeys: [.isRegularFileKey]) else { return [] }
        let basis = ordnerURL.standardizedFileURL.path(percentEncoded: false)
        var ergebnis: [String] = []
        for case let url as URL in aufzaehlung {
            guard (try url.resourceValues(forKeys: [.isRegularFileKey])).isRegularFile == true else { continue }
            var pfad = url.standardizedFileURL.path(percentEncoded: false)
            if pfad.hasPrefix(basis) { pfad.removeFirst(basis.count) }
            if pfad.hasPrefix("/") { pfad.removeFirst() }
            ergebnis.append(pfad.precomposedStringWithCanonicalMapping)
        }
        return ergebnis.sorted()
    }

    func daten(_ pfad: String) -> Data? {
        if let speicher { return speicher[pfad] }
        return try? Data(contentsOf: ordnerURL.appending(path: pfad))
    }

    func text(_ pfad: String) -> String? {
        daten(pfad).flatMap { String(data: $0, encoding: .utf8) }
    }

    func schreibe(_ pfad: String, _ text: String) throws {
        try schreibe(pfad, daten: Data(text.utf8))
    }

    func schreibe(_ pfad: String, daten: Data) throws {
        if let speicher {
            speicher[pfad] = daten
            return
        }
        let url = ordnerURL.appending(path: pfad)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try daten.write(to: url)
    }

    /// Ersetzt in einer Datei Text.
    func ersetze(_ pfad: String, _ alt: String, _ neu: String) throws {
        let vorher = try #require(text(pfad), "\(pfad) fehlt")
        #expect(vorher.contains(alt), "„\(alt)“ nicht in \(pfad)")
        try schreibe(pfad, vorher.replacingOccurrences(of: alt, with: neu))
    }

    /// Entfernt eine Datei oder einen Ordner samt Inhalt.
    func entferne(_ pfad: String) throws {
        if let speicher {
            speicher.dateien = speicher.dateien.filter { $0.key != pfad && !$0.key.hasPrefix(pfad + "/") }
            return
        }
        try FileManager.default.removeItem(at: ordnerURL.appending(path: pfad))
    }

    /// Verschiebt eine Datei oder einen Ordner.
    func verschiebe(_ von: String, _ nach: String) throws {
        if let speicher {
            var neu: [String: Data] = [:]
            for (pfad, daten) in speicher.dateien {
                if pfad == von {
                    neu[nach] = daten
                } else if pfad.hasPrefix(von + "/") {
                    neu[nach + pfad.dropFirst(von.count)] = daten
                } else {
                    neu[pfad] = daten
                }
            }
            speicher.dateien = neu
            return
        }
        let ziel = ordnerURL.appending(path: nach)
        try FileManager.default.createDirectory(at: ziel.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: ordnerURL.appending(path: von), to: ziel)
    }

    // MARK: Plan

    func zeile(_ kennung: String, in plan: OrdnerAbgleichPlan) -> OrdnerPlanZeile? {
        plan.zeile(OrdnerKennung(kennung))
    }

    func einordnung(_ kennung: String, in plan: OrdnerAbgleichPlan) -> OrdnerEinordnung? {
        zeile(kennung, in: plan)?.einordnung
    }

    /// Einordnungen, die nicht „unverändert“ sind (Kennung → Kurzname).
    func abweichungen(_ plan: OrdnerAbgleichPlan) -> [String: String] {
        var ergebnis: [String: String] = [:]
        for zeile in plan.zeilen where zeile.einordnung != .unveraendert { ergebnis[zeile.kennung.text] = zeile.einordnung.name }
        return ergebnis
    }
}

/// Uhr, die je Aufruf eine Sekunde weiterläuft.
nonisolated final class Zeitgeber: Sendable {
    private let sekunden = Mutex<Double>(1_800_000_000)
    func naechste() -> Date {
        sekunden.withLock { s in
            s += 1
            return Date(timeIntervalSince1970: s)
        }
    }
}
