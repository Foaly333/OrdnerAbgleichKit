//
//  TestBeispiel.swift
//  OrdnerAbgleichTestHilfen
//
//  Feste Kennungen, Beispielbestand und Uhr für die Tests von CoreKit und ViewKit.
//

import Foundation
import Synchronization
import OrdnerAbgleichCoreKit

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
