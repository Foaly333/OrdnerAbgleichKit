//
//  OrdnerAbgleichStand.swift
//  OrdnerAbgleichCoreKit
//
//  Stand des letzten Abgleichs (E8): je Kennung beide Signaturen, Art (als Text),
//  Hauptpfad und die von der App geschriebenen Dateien samt SHA-256. Liegt je
//  Ordner als JSON in Application Support der App, nicht im Ordner — dort wanderte er
//  mit jedem Branch-Wechsel und jedem Kopieren des Ordners mit.
//

import Foundation

// MARK: - Modell

/// Ein Objekt im Stand.
public nonisolated struct OrdnerStandEintrag: Codable, Sendable, Equatable {
    public var art: OrdnerArt
    /// Hauptdatei, wie die App sie geschrieben hat.
    public var pfad: String
    public var signaturAlles: String
    public var signaturLesbar: String
    /// Von der App geschriebene Dateien des Objekts: Pfad → SHA-256. Alte Dateien
    /// entfernt die App nur, wenn sie von ihr stammen und unverändert sind.
    public var dateien: [String: String]

    public init(art: OrdnerArt, pfad: String, signaturAlles: String, signaturLesbar: String, dateien: [String: String]) {
        self.art = art
        self.pfad = pfad
        self.signaturAlles = signaturAlles
        self.signaturLesbar = signaturLesbar
        self.dateien = dateien
    }

    public init<D>(_ objekt: OrdnerObjekt<D>) {
        self.init(art: objekt.art, pfad: objekt.pfad, signaturAlles: objekt.signaturAlles,
                  signaturLesbar: objekt.signaturLesbar, dateien: objekt.dateien.mapValues(\.hash))
    }
}

/// Stand eines Ordners.
public nonisolated struct OrdnerAbgleichStand: Codable, Sendable, Equatable {
    /// Formatversion der Stand-Datei, die dieses Paket schreibt und liest.
    public static let aktuelleFormatVersion = 1

    public var formatVersion: Int
    /// Ordner, für den der Stand gilt (Auskunft; der Dateiname ist sein Schlüssel).
    public var ordner: String
    public var zeitpunkt: Date
    /// Schlüssel: `OrdnerKennung.text`.
    public var objekte: [String: OrdnerStandEintrag]

    public init(formatVersion: Int = aktuelleFormatVersion, ordner: String, zeitpunkt: Date,
                objekte: [String: OrdnerStandEintrag]) {
        self.formatVersion = formatVersion
        self.ordner = ordner
        self.zeitpunkt = zeitpunkt
        self.objekte = objekte
    }

    /// Stand mit allen Objekten eines Lesevorgangs.
    public init<D>(ordner: String, zeitpunkt: Date, objekte: [OrdnerKennung: OrdnerObjekt<D>]) {
        self.init(ordner: ordner, zeitpunkt: zeitpunkt,
                  objekte: Dictionary(uniqueKeysWithValues: objekte.map { ($0.key.text, OrdnerStandEintrag($0.value)) }))
    }

    public subscript(kennung: OrdnerKennung) -> OrdnerStandEintrag? {
        objekte[kennung.text]
    }

    /// Alle Kennungen des Stands.
    public var kennungen: [OrdnerKennung] {
        objekte.keys.map(OrdnerKennung.init)
    }
}

/// Nur die Formatversion — gelesen, bevor der ganze Stand dekodiert wird.
nonisolated struct OrdnerAbgleichStandKopf: Decodable, Sendable {
    var formatVersion: Int
}

/// Ergebnis beim Laden eines Stands.
public nonisolated enum OrdnerStandLadeErgebnis: Sendable, Equatable {
    case keiner
    case geladen(OrdnerAbgleichStand)
    /// Unlesbar oder zu neu: gilt als „kein Stand“ und wird gemeldet.
    case unbrauchbar(grund: String)

    public var stand: OrdnerAbgleichStand? {
        if case .geladen(let stand) = self { stand } else { nil }
    }
}

// MARK: - Store

/// Ablage der Stände, je Ordner (`OrdnerAblage.standSchluessel`).
public nonisolated protocol OrdnerAbgleichStandStoreProtocol: Sendable {
    func lade(fuer ordner: String) -> OrdnerStandLadeErgebnis
    /// Speichert den Stand. Ein unbrauchbarer vorhandener Stand wird nicht
    /// stillschweigend überschrieben, sondern beiseitegelegt.
    /// - Returns: Name der beiseitegelegten Datei, sonst `nil`.
    @discardableResult
    func speichere(_ stand: OrdnerAbgleichStand, fuer ordner: String) throws -> String?
    /// Entfernt den Stand ohne Sicherung.
    func verwirf(fuer ordner: String) throws
    /// Legt den Stand beiseite statt ihn zu löschen (leerer Ordner, „Neu beginnen…“,
    /// „Ordner vergessen“) — wie einen unbrauchbaren.
    /// - Parameter anlass: Teil des Dateinamens, z. B. `leerer-ordner`.
    /// - Returns: Name der beiseitegelegten Datei; `nil`, wenn kein Stand vorlag.
    @discardableResult
    func legeBeiseite(fuer ordner: String, anlass: String, zeitpunkt: Date) throws -> String?
}

/// Je Ordner eine JSON-Datei `<Schlüssel>.json` unter `Application Support/<Name>/`;
/// der Schlüssel sind die ersten 32 Zeichen des SHA-256 von `standSchluessel`.
public nonisolated final class OrdnerAbgleichStandStore: OrdnerAbgleichStandStoreProtocol {

    private let verzeichnis: URL

    /// So viele beiseitegelegte Stände je Ordner bleiben liegen.
    public static let behalteBeiseitegelegte = 5

    /// - Parameter verzeichnis: Ablage; ohne Angabe `Application Support/OrdnerAbgleich`.
    public init(verzeichnis: URL? = nil) {
        self.verzeichnis = verzeichnis
            ?? URL.applicationSupportDirectory.appending(path: "OrdnerAbgleich", directoryHint: .isDirectory)
    }

    /// Dateiname (ohne Endung) des Stands für einen Ordner.
    public static func schluessel(fuer ordner: String) -> String {
        String(OrdnerHash.hex(ordner.precomposedStringWithCanonicalMapping).prefix(32))
    }

    /// Stand-Datei eines Ordners.
    public func datei(fuer ordner: String) -> URL {
        verzeichnis.appending(path: Self.schluessel(fuer: ordner) + ".json", directoryHint: .notDirectory)
    }

    public func lade(fuer ordner: String) -> OrdnerStandLadeErgebnis {
        let url = datei(fuer: ordner)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return .keiner }
        let daten: Data
        do {
            daten = try Data(contentsOf: url)
        } catch {
            return .unbrauchbar(grund: "Der Abgleichsstand ist nicht lesbar: \(error.localizedDescription)")
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let kopf = try? decoder.decode(OrdnerAbgleichStandKopf.self, from: daten) else {
            return .unbrauchbar(grund: "Der Abgleichsstand ist nicht lesbar (kein gültiges JSON mit formatVersion).")
        }
        guard kopf.formatVersion <= OrdnerAbgleichStand.aktuelleFormatVersion else {
            return .unbrauchbar(grund: "Der Abgleichsstand hat Formatversion \(kopf.formatVersion); diese App kennt nur bis \(OrdnerAbgleichStand.aktuelleFormatVersion).")
        }
        do {
            return .geladen(try decoder.decode(OrdnerAbgleichStand.self, from: daten))
        } catch {
            return .unbrauchbar(grund: "Der Abgleichsstand ist nicht lesbar: \(error.localizedDescription)")
        }
    }

    @discardableResult
    public func speichere(_ stand: OrdnerAbgleichStand, fuer ordner: String) throws -> String? {
        try FileManager.default.createDirectory(at: verzeichnis, withIntermediateDirectories: true)
        var beiseite: String?
        if case .unbrauchbar = lade(fuer: ordner) {
            beiseite = try legeBeiseite(fuer: ordner, anlass: "unbrauchbar", zeitpunkt: stand.zeitpunkt)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(stand).write(to: datei(fuer: ordner), options: .atomic)
        return beiseite
    }

    public func verwirf(fuer ordner: String) throws {
        let url = datei(fuer: ordner)
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return }
        try FileManager.default.removeItem(at: url)
    }

    /// Verschiebt die Stand-Datei nach `<Schlüssel>.<anlass>-<Sekunden>.json` daneben.
    @discardableResult
    public func legeBeiseite(fuer ordner: String, anlass: String, zeitpunkt: Date) throws -> String? {
        let fm = FileManager.default
        let url = datei(fuer: ordner)
        guard fm.fileExists(atPath: url.path(percentEncoded: false)) else { return nil }
        let name = Self.schluessel(fuer: ordner) + ".\(anlass)-\(Int(zeitpunkt.timeIntervalSince1970)).json"
        let ziel = verzeichnis.appending(path: name, directoryHint: .notDirectory)
        if fm.fileExists(atPath: ziel.path(percentEncoded: false)) { try fm.removeItem(at: ziel) }
        try fm.moveItem(at: url, to: ziel)
        raeumeBeiseitegelegteAuf(fuer: ordner)
        return name
    }

    /// Beiseitegelegte Stände dieses Ordners, jüngster zuerst (nach den Sekunden im
    /// Namen, bei Gleichstand nach Namen).
    public func beiseitegelegte(fuer ordner: String) -> [String] {
        let praefix = Self.schluessel(fuer: ordner) + "."
        let namen = (try? FileManager.default.contentsOfDirectory(atPath: verzeichnis.path(percentEncoded: false))) ?? []
        func sekunden(_ name: String) -> Int {
            let ohneEndung = name.dropLast(".json".count)
            guard let strich = ohneEndung.lastIndex(of: "-") else { return 0 }
            return Int(ohneEndung[ohneEndung.index(after: strich)...]) ?? 0
        }
        return namen
            .filter { $0.hasPrefix(praefix) && $0.hasSuffix(".json") && $0 != praefix + "json" }
            .sorted { sekunden($0) != sekunden($1) ? sekunden($0) > sekunden($1) : $0 > $1 }
    }

    /// Löscht ältere beiseitegelegte Stände; es bleiben die jüngsten
    /// `behalteBeiseitegelegte`. Scheitert das Löschen, bleibt die Datei liegen.
    private func raeumeBeiseitegelegteAuf(fuer ordner: String) {
        for name in beiseitegelegte(fuer: ordner).dropFirst(Self.behalteBeiseitegelegte) {
            try? FileManager.default.removeItem(at: verzeichnis.appending(path: name, directoryHint: .notDirectory))
        }
    }
}
