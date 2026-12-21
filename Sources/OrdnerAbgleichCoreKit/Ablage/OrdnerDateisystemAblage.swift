//
//  OrdnerDateisystemAblage.swift
//  OrdnerAbgleichCoreKit
//
//  Ein echter Ordner als Ablage. Lesen und Schreiben laufen über
//  `NSFileCoordinator` (iCloud Drive, Dateien-App und andere Prozesse sehen einen
//  konsistenten Zustand) und werden von der Engine abseits des MainActors gerufen.
//  Den Sicherheitsbereich öffnet der Aufrufer (`OrdnerZugriff.mitZugriff`) für die
//  ganze Dauer eines Laufs — träge Inhalte werden auch nach dem Lesen noch geladen.
//

import Foundation

/// Ein Ordner im Dateisystem.
public nonisolated struct OrdnerDateisystemAblage: OrdnerAblage {

    /// Die Wurzel.
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// Der Pfad ohne Schrägstrich am Ende, in NFC.
    public var standSchluessel: String {
        var pfad = url.standardizedFileURL.path(percentEncoded: false).precomposedStringWithCanonicalMapping
        while pfad.count > 1, pfad.hasSuffix("/") { pfad.removeLast() }
        return pfad
    }

    public var anzeigeName: String { url.lastPathComponent }

    private func pruefeOrdner() throws {
        let pfad = url.path(percentEncoded: false)
        var istOrdner: ObjCBool = false
        guard FileManager.default.fileExists(atPath: pfad, isDirectory: &istOrdner), istOrdner.boolValue else {
            throw OrdnerAbgleichFehler.keinOrdner(pfad: pfad)
        }
    }

    public func liesBestand(_ regeln: OrdnerLeseRegeln) throws -> [String: OrdnerDateiInhalt] {
        try pruefeOrdner()
        var ergebnis: [String: OrdnerDateiInhalt] = [:]
        var fehler: Error?
        var koordinationsFehler: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(
            readingItemAt: url, options: [], error: &koordinationsFehler
        ) { wurzel in
            do {
                let zugriff = Zugriff(wurzel: wurzel, regeln: regeln)
                for pfad in try zugriff.vorhandeneDateien() {
                    do {
                        ergebnis[pfad] = try OrdnerDateiInhalt.lies(datei: zugriff.url(pfad), grosseDateiAb: regeln.grosseDateiAb)
                    } catch {
                        throw OrdnerAbgleichFehler.lesenFehlgeschlagen(pfad: pfad, detail: error.localizedDescription)
                    }
                }
            } catch {
                fehler = error
            }
        }
        if let koordinationsFehler {
            throw OrdnerAbgleichFehler.lesenFehlgeschlagen(pfad: url.path(percentEncoded: false),
                                                           detail: koordinationsFehler.localizedDescription)
        }
        if let fehler { throw fehler }
        return ergebnis
    }

    public func koordiniert<T>(_ regeln: OrdnerLeseRegeln, _ arbeit: (any OrdnerAblageZugriff) throws -> T) throws -> T {
        try pruefeOrdner()
        var ergebnis: Result<T, Error>?
        var koordinationsFehler: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(
            writingItemAt: url, options: .forMerging, error: &koordinationsFehler
        ) { wurzel in
            ergebnis = Result { try arbeit(Zugriff(wurzel: wurzel, regeln: regeln)) }
        }
        if let koordinationsFehler {
            throw OrdnerAbgleichFehler.schreibenFehlgeschlagen(pfad: url.path(percentEncoded: false),
                                                               detail: koordinationsFehler.localizedDescription)
        }
        guard let ergebnis else {
            throw OrdnerAbgleichFehler.schreibenFehlgeschlagen(pfad: url.path(percentEncoded: false),
                                                               detail: "Die Koordination hat nicht stattgefunden.")
        }
        return try ergebnis.get()
    }

    // MARK: - Zugriff

    private struct Zugriff: OrdnerAblageZugriff {
        let wurzel: URL
        let regeln: OrdnerLeseRegeln
        private var fm: FileManager { .default }

        func url(_ pfad: String) -> URL { wurzel.appending(path: pfad, directoryHint: .notDirectory) }

        func vorhandeneDateien() throws -> [String] {
            var ergebnis: [String] = []
            guard let aufzaehlung = fm.enumerator(atPath: wurzel.path(percentEncoded: false)) else { return ergebnis }
            while let eintrag = aufzaehlung.nextObject() as? String {
                let pfad = eintrag.precomposedStringWithCanonicalMapping
                let typ = aufzaehlung.fileAttributes?[.type] as? FileAttributeType
                if typ == .typeDirectory {
                    if !pfad.contains("/"), regeln.uebergehtOrdner(pfad) { aufzaehlung.skipDescendants() }
                    continue
                }
                guard typ == .typeRegular, !regeln.uebergehtDatei(pfad) else { continue }
                ergebnis.append(pfad)
            }
            return ergebnis
        }

        func hash(_ pfad: String) throws -> String {
            do {
                return try OrdnerHash.hex(datei: url(pfad)).hash
            } catch {
                throw OrdnerAbgleichFehler.lesenFehlgeschlagen(pfad: pfad, detail: error.localizedDescription)
            }
        }

        private func mitFehler(_ pfad: String, _ arbeit: () throws -> Void) throws {
            do {
                try arbeit()
            } catch let fehler as OrdnerAbgleichFehler {
                throw fehler
            } catch {
                throw OrdnerAbgleichFehler.schreibenFehlgeschlagen(pfad: pfad, detail: error.localizedDescription)
            }
        }

        private func legeOrdnerAn(fuer ziel: URL) throws {
            try fm.createDirectory(at: ziel.deletingLastPathComponent(), withIntermediateDirectories: true)
        }

        func schreibe(_ inhalt: OrdnerDateiInhalt, nach pfad: String) throws {
            try mitFehler(pfad) {
                let ziel = url(pfad)
                try legeOrdnerAn(fuer: ziel)
                if let quelle = inhalt.dateiURL {
                    // Große Dateien kopieren statt laden; erst daneben, dann tauschen.
                    let zwischen = ziel.deletingLastPathComponent()
                        .appending(path: ".\(ziel.lastPathComponent).\(UUID().uuidString).tmp", directoryHint: .notDirectory)
                    try fm.copyItem(at: quelle, to: zwischen)
                    if fm.fileExists(atPath: ziel.path(percentEncoded: false)) {
                        _ = try fm.replaceItemAt(ziel, withItemAt: zwischen)
                    } else {
                        try fm.moveItem(at: zwischen, to: ziel)
                    }
                } else {
                    try inhalt.daten().write(to: ziel, options: .atomic)
                }
            }
        }

        func verschiebe(von: String, nach: String) throws {
            try mitFehler(nach) {
                let ziel = url(nach)
                try legeOrdnerAn(fuer: ziel)
                try fm.moveItem(at: url(von), to: ziel)
            }
        }

        func kopiere(von: String, nach: String) throws {
            try mitFehler(nach) {
                let ziel = url(nach)
                try legeOrdnerAn(fuer: ziel)
                try fm.copyItem(at: url(von), to: ziel)
            }
        }

        func entferne(_ pfad: String) throws {
            try mitFehler(pfad) { try fm.removeItem(at: url(pfad)) }
        }

        func existiert(_ pfad: String) -> Bool {
            fm.fileExists(atPath: url(pfad).path(percentEncoded: false))
        }

        func raeumeLeereOrdnerAuf(_ ordner: Set<String>) {
            for pfad in ordner.sorted(by: { OrdnerPfad.tiefe($0) > OrdnerPfad.tiefe($1) }) where pfad.contains("/") {
                let ordnerURL = wurzel.appending(path: pfad, directoryHint: .isDirectory)
                guard let inhalt = try? fm.contentsOfDirectory(atPath: ordnerURL.path(percentEncoded: false)) else { continue }
                guard inhalt.allSatisfy({ regeln.ignorierteDateinamen.contains($0) }) else { continue }
                try? fm.removeItem(at: ordnerURL)
            }
        }
    }
}
