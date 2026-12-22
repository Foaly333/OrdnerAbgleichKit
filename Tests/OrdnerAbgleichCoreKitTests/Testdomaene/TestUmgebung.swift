//
//  TestUmgebung.swift
//  OrdnerAbgleichCoreKitTests
//
//  Engine mit Testdomäne über einem temporären Ordner oder einer Speicher-Ablage;
//  Werkzeuge, um „außen“ Dateien zu ändern.
//

import Foundation
import Testing
import OrdnerAbgleichCoreKit
@testable import OrdnerAbgleichTestHilfen

nonisolated enum AblageArt: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case ordner
    case speicher
    var testDescription: String { rawValue }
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
         konfiguration: OrdnerAbgleichKonfiguration = .init(grosseDateiAb: 64), strengeVerweise: Bool = false,
         weicheVerweise: Bool = false) throws {
        self.art = art
        wurzel = FileManager.default.temporaryDirectory
            .appending(path: "OrdnerAbgleichKitTest-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: wurzel.appending(path: "ordner"), withIntermediateDirectories: true)
        speicher = art == .speicher ? OrdnerSpeicherAblage(name: "test") : nil
        domaene = TestDomaene(zustand, konfiguration: konfiguration, strengeVerweise: strengeVerweise,
                              weicheVerweise: weicheVerweise)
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
