//
//  OrdnerZugriff.swift
//  OrdnerAbgleichCoreKit
//
//  Dauerhafter Zugriff auf einen vom Nutzer gewählten Ordner über ein Bookmark (E9).
//
//  Bookmark-Optionen je Plattform:
//  - iOS/iPadOS (auch „Designed for iPad“ auf dem Mac): Erzeugen mit leeren Optionen —
//    ein unter iOS erzeugtes Bookmark trägt den Sicherheitsbereich implizit;
//    `.withSecurityScope` gibt es dort nicht. Kein `.minimalBookmark` (für dauerhafte
//    Ablage nicht gedacht), kein `.withoutImplicitSecurityScope`.
//  - macOS (nativ, Sandbox): Erzeugen und Auflösen mit `.withSecurityScope`. Die App
//    braucht dafür die Berechtigung `com.apple.security.files.bookmarks.app-scope`
//    und `com.apple.security.files.user-selected.read-write`.
//  Aufgelöst wird mit `.withoutUI` (kein Dialog beim Start) und
//  `.withoutImplicitStartAccessing`: Beginn und Ende des Zugriffs stehen nur an einer
//  Stelle (`mitZugriff`) und werden paarweise gerufen.
//

import Foundation

/// Fehler beim Merken, Auflösen und Benutzen des gewählten Ordners.
public nonisolated enum OrdnerZugriffFehler: LocalizedError, Equatable, Sendable {
    case keinOrdnerGespeichert
    case keinOrdner(pfad: String)
    case bookmarkErstellenFehlgeschlagen(String)
    case bookmarkAufloesenFehlgeschlagen(String)

    public var errorDescription: String? {
        switch self {
        case .keinOrdnerGespeichert:
            "Es ist kein Ordner gespeichert."
        case .keinOrdner(let pfad):
            "„\(pfad)“ ist kein Ordner."
        case .bookmarkErstellenFehlgeschlagen(let detail):
            "Der Ordner konnte nicht gemerkt werden: \(detail)"
        case .bookmarkAufloesenFehlgeschlagen(let detail):
            "Der gemerkte Ordner ist nicht mehr erreichbar: \(detail)"
        }
    }
}

/// Wo das Bookmark liegt. Standard: `UserDefaults`.
public protocol OrdnerBookmarkAblageProtocol: AnyObject {
    func ladeBookmark() -> Data?
    func speichereBookmark(_ daten: Data)
    func entferneBookmark()
}

/// Bookmark in `UserDefaults` unter einem Schlüssel.
public final class UserDefaultsBookmarkAblage: OrdnerBookmarkAblageProtocol {
    private let defaults: UserDefaults
    private let schluessel: String

    public init(defaults: UserDefaults = .standard, schluessel: String = "ordnerAbgleich.bookmark") {
        self.defaults = defaults
        self.schluessel = schluessel
    }

    public func ladeBookmark() -> Data? { defaults.data(forKey: schluessel) }
    public func speichereBookmark(_ daten: Data) { defaults.set(daten, forKey: schluessel) }
    public func entferneBookmark() { defaults.removeObject(forKey: schluessel) }
}

/// Ein aufgelöster Ordner samt Zustand des Zugriffs.
public nonisolated struct AufgeloesterOrdner: Equatable, Sendable {
    public let url: URL
    /// Das Bookmark war veraltet und wurde neu gespeichert.
    public let bookmarkErneuert: Bool
    /// Der Sicherheitsbereich wurde geöffnet (nur innerhalb von `mitZugriff` gesetzt).
    public var bereichGestartet: Bool = false

    /// Die Ablage für die Engine.
    public var ablage: OrdnerDateisystemAblage { OrdnerDateisystemAblage(url: url) }
}

/// Merkt sich einen vom Nutzer gewählten Ordner dauerhaft und öffnet den Zugriff darauf.
public protocol OrdnerZugriffProtocol: AnyObject {
    /// Es liegt ein gespeichertes Bookmark vor.
    var hatGespeichertenOrdner: Bool { get }
    /// Legt für die gewählte Ordner-URL ein Bookmark an und speichert es.
    @discardableResult
    func merkeOrdner(_ url: URL) throws -> URL
    /// Löst das gespeicherte Bookmark auf; ein veraltetes wird neu gespeichert.
    func loeseOrdnerAuf() throws -> AufgeloesterOrdner
    /// Verwirft das gespeicherte Bookmark. Der Ordner und seine Dateien bleiben.
    func vergiss()
}

extension OrdnerZugriffProtocol {
    /// Führt `arbeit` mit geöffnetem Sicherheitsbereich des gemerkten Ordners aus und
    /// schließt ihn danach wieder — auch wenn `arbeit` den MainActor verlässt.
    public func mitZugriff<T>(_ arbeit: (AufgeloesterOrdner) async throws -> T) async throws -> T {
        var ordner = try loeseOrdnerAuf()
        let gestartet = ordner.url.startAccessingSecurityScopedResource()
        defer { if gestartet { ordner.url.stopAccessingSecurityScopedResource() } }
        ordner.bereichGestartet = gestartet
        return try await arbeit(ordner)
    }
}

/// Bookmark-Zugriff auf den gewählten Ordner.
public final class OrdnerZugriff: OrdnerZugriffProtocol {

    private let ablage: OrdnerBookmarkAblageProtocol

    /// - Parameter ablage: wo das Bookmark liegt; Standard `UserDefaults`.
    public init(ablage: OrdnerBookmarkAblageProtocol = UserDefaultsBookmarkAblage()) {
        self.ablage = ablage
    }

    public var hatGespeichertenOrdner: Bool { ablage.ladeBookmark() != nil }

    #if os(macOS)
    private static let erzeugenOptionen: URL.BookmarkCreationOptions = [.withSecurityScope]
    private static let aufloesenOptionen: URL.BookmarkResolutionOptions = [
        .withSecurityScope, .withoutUI, .withoutImplicitStartAccessing,
    ]
    #else
    private static let erzeugenOptionen: URL.BookmarkCreationOptions = []
    private static let aufloesenOptionen: URL.BookmarkResolutionOptions = [.withoutUI, .withoutImplicitStartAccessing]
    #endif

    @discardableResult
    public func merkeOrdner(_ url: URL) throws -> URL {
        // Die URL aus dem Dateidialog ist sicherheitsbeschränkt: Ohne geöffneten Bereich
        // lässt sich weder ihr Typ lesen noch ein Bookmark erzeugen.
        let gestartet = url.startAccessingSecurityScopedResource()
        defer { if gestartet { url.stopAccessingSecurityScopedResource() } }

        var istOrdner: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false), isDirectory: &istOrdner),
              istOrdner.boolValue else {
            throw OrdnerZugriffFehler.keinOrdner(pfad: url.path(percentEncoded: false))
        }
        let daten: Data
        do {
            daten = try url.bookmarkData(options: Self.erzeugenOptionen, includingResourceValuesForKeys: nil, relativeTo: nil)
        } catch {
            throw OrdnerZugriffFehler.bookmarkErstellenFehlgeschlagen(error.localizedDescription)
        }
        ablage.speichereBookmark(daten)
        return url
    }

    public func loeseOrdnerAuf() throws -> AufgeloesterOrdner {
        guard let daten = ablage.ladeBookmark() else {
            throw OrdnerZugriffFehler.keinOrdnerGespeichert
        }
        var veraltet = false
        let url: URL
        do {
            url = try URL(resolvingBookmarkData: daten, options: Self.aufloesenOptionen,
                          relativeTo: nil, bookmarkDataIsStale: &veraltet)
        } catch {
            throw OrdnerZugriffFehler.bookmarkAufloesenFehlgeschlagen(error.localizedDescription)
        }
        if veraltet {
            // Ein veraltetes Bookmark führt noch zum Ordner, verliert seine Gültigkeit
            // aber beim nächsten Umzug — darum sofort neu anlegen.
            try merkeOrdner(url)
        }
        return AufgeloesterOrdner(url: url, bookmarkErneuert: veraltet)
    }

    public func vergiss() {
        ablage.entferneBookmark()
    }
}
