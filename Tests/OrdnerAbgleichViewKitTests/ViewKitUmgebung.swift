//
//  ViewKitUmgebung.swift
//  OrdnerAbgleichViewKitTests
//
//  ViewModel der Einstiegsansicht über der Testdomäne und einer Speicher-Ablage,
//  Stand in einem temporären Verzeichnis; Werkzeuge, um „außen“ zu ändern.
//

import Foundation
import Testing
@testable import OrdnerAbgleichCoreKit
@testable import OrdnerAbgleichViewKit
@testable import OrdnerAbgleichTestHilfen

@MainActor
final class ViewKitUmgebung {
    let speicher: OrdnerSpeicherAblage
    let domaene: TestDomaene
    let viewModel: OrdnerAbgleichViewModel
    private let standVerzeichnis: URL

    /// Pfade im Ordner nach dem ersten Schreiben (Beispielbestand).
    static let n1 = "mappen/Alpha/Erste.notiz/notiz.yaml"
    static let n2 = "mappen/Alpha/Zweite.notiz"
    static let n3 = "ohne-mappe/Dritte.notiz"

    init(_ zustand: TestZustand = K.beispiel, konfiguration: OrdnerAbgleichKonfiguration = .init(grosseDateiAb: 64)) {
        speicher = OrdnerSpeicherAblage(name: "viewkit-\(UUID().uuidString)")
        domaene = TestDomaene(zustand, konfiguration: konfiguration)
        standVerzeichnis = FileManager.default.temporaryDirectory
            .appending(path: "OrdnerAbgleichViewKitTest-\(UUID().uuidString)", directoryHint: .isDirectory)
        let zeit = Zeitgeber()
        viewModel = OrdnerAbgleichViewModel(domaene: domaene, quelle: .ablage(speicher),
                                            standStore: OrdnerAbgleichStandStore(verzeichnis: standVerzeichnis),
                                            jetzt: { zeit.naechste() })
    }

    func aufraeumen() {
        try? FileManager.default.removeItem(at: standVerzeichnis)
    }

    /// Erstes Schreiben; danach ist alles abgeglichen.
    func schreibe() async throws {
        await viewModel.schreibeInOrdner()
        #expect(viewModel.fehlermeldung == nil)
        try #require(viewModel.letztesErgebnis != nil)
    }

    /// „Abgleichen…“ und die Vorschau.
    func vorschau() async throws -> OrdnerAbgleichVorschauViewModel {
        await viewModel.starteAbgleich()
        #expect(viewModel.fehlermeldung == nil, "\(viewModel.fehlermeldung ?? "")")
        return try #require(viewModel.vorschau)
    }

    // MARK: Außen

    func text(_ pfad: String) -> String? { speicher.text(pfad) }

    func schreibe(_ pfad: String, _ text: String) {
        speicher[pfad] = Data(text.utf8)
    }

    func ersetze(_ pfad: String, _ alt: String, _ neu: String) throws {
        let vorher = try #require(text(pfad), "\(pfad) fehlt")
        #expect(vorher.contains(alt))
        schreibe(pfad, vorher.replacingOccurrences(of: alt, with: neu))
    }

    func entferne(_ pfad: String) {
        speicher.dateien = speicher.dateien.filter { $0.key != pfad && !$0.key.hasPrefix(pfad + "/") }
    }

    func verschiebe(_ von: String, _ nach: String) {
        var neu: [String: Data] = [:]
        for (pfad, daten) in speicher.dateien {
            if pfad == von || pfad.hasPrefix(von + "/") { neu[nach + pfad.dropFirst(von.count)] = daten } else { neu[pfad] = daten }
        }
        speicher.dateien = neu
    }
}

/// Gemerkter Ordner ohne Bookmark: für die Pfade „kein Ordner“, „nicht erreichbar“,
/// „gewählt“ und „vergessen“.
@MainActor
final class TestZugriff: OrdnerZugriffProtocol {
    var url: URL?
    var aufloesenFehler: OrdnerZugriffFehler?
    private(set) var vergessen = 0

    init(url: URL? = nil) { self.url = url }

    var hatGespeichertenOrdner: Bool { url != nil }

    func merkeOrdner(_ url: URL) throws -> URL {
        var istOrdner: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false), isDirectory: &istOrdner),
              istOrdner.boolValue else {
            throw OrdnerZugriffFehler.keinOrdner(pfad: url.path(percentEncoded: false))
        }
        self.url = url
        return url
    }

    func loeseOrdnerAuf() throws -> AufgeloesterOrdner {
        if let aufloesenFehler { throw aufloesenFehler }
        guard let url else { throw OrdnerZugriffFehler.keinOrdnerGespeichert }
        return AufgeloesterOrdner(url: url, bookmarkErneuert: false)
    }

    func vergiss() {
        url = nil
        vergessen += 1
    }
}
