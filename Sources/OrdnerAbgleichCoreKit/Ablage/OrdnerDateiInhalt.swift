//
//  OrdnerDateiInhalt.swift
//  OrdnerAbgleichCoreKit
//
//  Inhalt einer Datei im Abgleich: immer mit SHA-256, die Bytes entweder im
//  Speicher oder träge (aus einer Datei bzw. über eine Lade-Closure). So muss ein
//  großer Bestand (zehntausende Dateien, Bilder bis in den GB-Bereich) nie ganz im
//  Speicher liegen: Einordnung, Stand und Signaturen brauchen nur den Hash, geladen
//  wird ein großer Inhalt erst beim Schreiben bzw. vom Leser der App, wenn er ihn
//  wirklich braucht.
//

import CryptoKit
import Foundation

/// Inhalt einer Datei samt SHA-256.
public nonisolated struct OrdnerDateiInhalt: Sendable, Equatable, CustomStringConvertible {

    /// SHA-256 des Inhalts als Hex-Text (64 Zeichen, klein).
    public let hash: String
    /// Größe in Bytes, soweit bekannt.
    public let groesse: Int?
    private let quelle: Quelle

    private enum Quelle: Sendable {
        case daten(Data)
        case datei(URL)
        case laden(@Sendable () throws -> Data)
    }

    /// Inhalt im Speicher; der Hash wird gerechnet.
    public init(_ daten: Data) {
        self.hash = OrdnerHash.hex(daten)
        self.groesse = daten.count
        self.quelle = .daten(daten)
    }

    /// UTF-8-Text im Speicher.
    public init(text: String) {
        self.init(Data(text.utf8))
    }

    /// Träger Inhalt mit bekanntem Hash: geladen wird erst über `daten()`.
    /// - Parameters:
    ///   - hash: SHA-256 des Inhalts als Hex-Text. Die App verantwortet, dass er stimmt
    ///     (z. B. aus einem inhaltsadressierten Bildspeicher).
    ///   - laden: liefert die Bytes; darf aus jedem Thread gerufen werden.
    public init(hash: String, groesse: Int? = nil, laden: @escaping @Sendable () throws -> Data) {
        self.hash = hash.lowercased()
        self.groesse = groesse
        self.quelle = .laden(laden)
    }

    /// Träger Inhalt einer Datei mit bekanntem Hash. Beim Schreiben in einen Ordner
    /// wird die Datei kopiert statt geladen.
    public init(datei url: URL, hash: String, groesse: Int? = nil) {
        self.hash = hash.lowercased()
        self.groesse = groesse
        self.quelle = .datei(url)
    }

    /// Liest eine Datei: bis `grosseDateiAb` Bytes in den Speicher, größere träge
    /// (der Hash wird in Blöcken gerechnet, die Bytes bleiben auf der Platte).
    public static func lies(datei url: URL, grosseDateiAb: Int) throws -> OrdnerDateiInhalt {
        let groesse = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if groesse < grosseDateiAb {
            return OrdnerDateiInhalt(try Data(contentsOf: url))
        }
        let (hash, gezaehlt) = try OrdnerHash.hex(datei: url)
        return OrdnerDateiInhalt(datei: url, hash: hash, groesse: gezaehlt)
    }

    /// Die Bytes; bei trägem Inhalt werden sie jetzt geladen.
    public func daten() throws -> Data {
        switch quelle {
        case .daten(let daten): daten
        case .datei(let url): try Data(contentsOf: url)
        case .laden(let laden): try laden()
        }
    }

    /// Die Bytes, falls sie schon im Speicher liegen.
    public var imSpeicher: Data? {
        if case .daten(let daten) = quelle { daten } else { nil }
    }

    /// Die Datei, aus der der Inhalt träge stammt.
    public var dateiURL: URL? {
        if case .datei(let url) = quelle { url } else { nil }
    }

    /// Der Inhalt ist träge (noch nicht im Speicher).
    public var istTraege: Bool { imSpeicher == nil }

    /// Text (UTF-8), falls der Inhalt im Speicher liegt und gültiges UTF-8 ist.
    public var text: String? {
        imSpeicher.flatMap { String(data: $0, encoding: .utf8) }
    }

    /// Gleich heißt: gleicher Hash.
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.hash == rhs.hash }

    public var description: String { "sha256:\(hash.prefix(12))…" }
}

/// SHA-256 als Hex-Text — stabil über Läufe und Prozesse (anders als `Hasher`).
public nonisolated enum OrdnerHash {

    /// SHA-256 der Bytes.
    public static func hex(_ daten: Data) -> String {
        SHA256.hash(data: daten).map { String(format: "%02x", $0) }.joined()
    }

    /// SHA-256 eines UTF-8-Texts.
    public static func hex(_ text: String) -> String {
        hex(Data(text.utf8))
    }

    /// SHA-256 einer Datei, in Blöcken gelesen; dazu die Größe.
    public static func hex(datei url: URL) throws -> (hash: String, groesse: Int) {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        var groesse = 0
        while let block = try handle.read(upToCount: 1 << 20), !block.isEmpty {
            hasher.update(data: block)
            groesse += block.count
        }
        return (hasher.finalize().map { String(format: "%02x", $0) }.joined(), groesse)
    }
}
