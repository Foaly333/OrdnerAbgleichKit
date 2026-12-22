//
//  OrdnerMessung.swift
//  OrdnerAbgleichCoreKit
//
//  Zeitmessung der Phasen eines Laufs (K12): Signposts für Instruments (Subsystem
//  `OrdnerAbgleichKit`, Kategorie „Phasen“) und, wenn gesetzt, ein Melder, der je Phase
//  die Dauer bekommt — für Messroutinen in Tests und Apps. Ohne Melder kostet die
//  Messung nur den Signpost.
//

import Foundation
import os

/// Dauer einer Phase eines Laufs (Planen, Anwenden, Hinausschreiben).
public nonisolated struct OrdnerMesswert: Sendable, Equatable {
    /// Name der Phase, z. B. `abbild`, `lies.ordner`, `signatur.app`, `verweise`, `einordnen`,
    /// `vorpruefung`, `einlesen`, `hinausPlanen`, `schreiben`, `stand`.
    public let phase: String
    /// Gemessene Dauer.
    public let dauer: Duration

    /// Legt einen Messwert an.
    public init(phase: String, dauer: Duration) {
        self.phase = phase
        self.dauer = dauer
    }

    /// Dauer in Sekunden.
    public var sekunden: Double {
        Double(dauer.components.seconds) + Double(dauer.components.attoseconds) / 1e18
    }
}

/// Empfängt je Phase die Dauer. Wird aus beliebigen Threads gerufen.
public typealias OrdnerMessMelder = @Sendable (OrdnerMesswert) -> Void

/// Sammelt Messwerte threadsicher, z. B. für einen Zeit-Test.
public final nonisolated class OrdnerMessSammler: Sendable {
    private let werte = OSAllocatedUnfairLock<[OrdnerMesswert]>(initialState: [])

    /// Leerer Sammler.
    public init() {}

    /// Melder, der in diesen Sammler schreibt.
    public var melder: OrdnerMessMelder {
        { [werte] wert in werte.withLock { $0.append(wert) } }
    }

    /// Alle Messwerte in Meldereihenfolge.
    public var alle: [OrdnerMesswert] { werte.withLock { $0 } }

    /// Summe je Phase in Sekunden.
    public var summeJePhase: [String: Double] {
        var summe: [String: Double] = [:]
        for wert in alle { summe[wert.phase, default: 0] += wert.sekunden }
        return summe
    }

    /// Lesbare Zeilen „phase: 0,123 s“ in Meldereihenfolge (erste Meldung je Phase).
    public var bericht: String {
        var reihenfolge: [String] = []
        for wert in alle where !reihenfolge.contains(wert.phase) { reihenfolge.append(wert.phase) }
        let summe = summeJePhase
        return reihenfolge.map { String(format: "%@: %.3f s", $0, summe[$0] ?? 0) }.joined(separator: "\n")
    }

    /// Verwirft alle Messwerte.
    public func leere() { werte.withLock { $0.removeAll() } }
}

/// Misst eine Phase: Signpost-Intervall „Phase“ (Subsystem `OrdnerAbgleichKit`) und,
/// wenn gesetzt, ein Messwert an den Melder. Auch für Apps, die ihre eigenen Schritte
/// (Abbild sammeln, Einlesen) in dieselbe Messung einreihen wollen.
public nonisolated enum OrdnerMessen {
    static let signposter = OSSignposter(subsystem: "OrdnerAbgleichKit", category: "Phasen")

    /// Führt `block` aus und meldet seine Dauer unter `phase`.
    public static func miss<T>(_ phase: String, _ melder: OrdnerMessMelder?, _ block: () throws -> T) rethrows -> T {
        let id = signposter.makeSignpostID()
        let zustand = signposter.beginInterval("Phase", id: id, "\(phase, privacy: .public)")
        let uhr = ContinuousClock()
        let start = uhr.now
        defer {
            signposter.endInterval("Phase", zustand)
            melder?(OrdnerMesswert(phase: phase, dauer: uhr.now - start))
        }
        return try block()
    }

    /// Wie oben, für asynchrone Arbeit.
    public static func miss<T>(_ phase: String, _ melder: OrdnerMessMelder?, _ block: () async throws -> T) async rethrows -> T {
        let id = signposter.makeSignpostID()
        let zustand = signposter.beginInterval("Phase", id: id, "\(phase, privacy: .public)")
        let uhr = ContinuousClock()
        let start = uhr.now
        defer {
            signposter.endInterval("Phase", zustand)
            melder?(OrdnerMesswert(phase: phase, dauer: uhr.now - start))
        }
        return try await block()
    }
}
