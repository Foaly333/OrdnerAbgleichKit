//
//  OrdnerAbgleichAnbindung.swift
//  OrdnerAbgleichViewKit
//
//  Verbindet die ViewModels mit Engine und Ordner, ohne dass sie den Typ der
//  Andockstelle kennen: `OrdnerAbgleichDienst` verbirgt die generische Engine,
//  `OrdnerQuelle` sagt, woher die Ablage kommt (gemerkter Ordner, fester Ordner,
//  beliebige Ablage), und `OrdnerAbgleichAnbindung` führt beides zusammen.
//

import Foundation
import OrdnerAbgleichCoreKit

// MARK: - Dienst

/// Die Engine ohne Typparameter.
@MainActor
protocol OrdnerAbgleichDienst: AnyObject {
    /// Name des Papierkorb-Ordners (für Erklärungen).
    var papierkorb: String { get }
    func standStatus(fuer ablage: any OrdnerAblage) -> OrdnerStandStatus
    func verwirfStand(fuer ablage: any OrdnerAblage) throws
    func plane(in ablage: any OrdnerAblage, fortschritt: OrdnerFortschrittMelder?) async throws -> OrdnerAbgleichPlan
    func wendeAn(plan: OrdnerAbgleichPlan, auswahl: Set<OrdnerKennung>, entscheidungen: OrdnerEntscheidungen,
                 in ablage: any OrdnerAblage, fortschritt: OrdnerFortschrittMelder?) async throws -> OrdnerAnwendeErgebnis
    func schreibe(in ablage: any OrdnerAblage, fortschritt: OrdnerFortschrittMelder?) async throws -> OrdnerSchreibErgebnis
}

/// `OrdnerAbgleichDienst` über `OrdnerAbgleichEngine`.
@MainActor
final class OrdnerEngineDienst<Domaene: OrdnerAbgleichDomaene>: OrdnerAbgleichDienst {
    let engine: OrdnerAbgleichEngine<Domaene>

    init(engine: OrdnerAbgleichEngine<Domaene>) {
        self.engine = engine
    }

    var papierkorb: String { engine.domaene.konfiguration.papierkorb }

    func standStatus(fuer ablage: any OrdnerAblage) -> OrdnerStandStatus {
        engine.standStatus(fuer: ablage)
    }

    func verwirfStand(fuer ablage: any OrdnerAblage) throws {
        try engine.verwirfStand(fuer: ablage)
    }

    func plane(in ablage: any OrdnerAblage, fortschritt: OrdnerFortschrittMelder?) async throws -> OrdnerAbgleichPlan {
        try await engine.plane(in: ablage, fortschritt: fortschritt)
    }

    func wendeAn(plan: OrdnerAbgleichPlan, auswahl: Set<OrdnerKennung>, entscheidungen: OrdnerEntscheidungen,
                 in ablage: any OrdnerAblage, fortschritt: OrdnerFortschrittMelder?) async throws -> OrdnerAnwendeErgebnis {
        try await engine.wendeAn(plan: plan, auswahl: auswahl, entscheidungen: entscheidungen, in: ablage,
                                 fortschritt: fortschritt)
    }

    func schreibe(in ablage: any OrdnerAblage, fortschritt: OrdnerFortschrittMelder?) async throws -> OrdnerSchreibErgebnis {
        try await engine.schreibe(in: ablage, fortschritt: fortschritt)
    }
}

// MARK: - Quelle

/// Woher die Ablage kommt.
enum OrdnerQuelle {
    /// Der vom Nutzer gewählte, per Bookmark gemerkte Ordner.
    case gemerkt(any OrdnerZugriffProtocol)
    /// Ein fest vorgegebener Ordner (Prüfung im Simulator, Vorschauen); keine Dateiauswahl.
    case fest(URL)
    /// Eine beliebige Ablage (Speicher-Ablage in Tests und SwiftUI-Vorschauen).
    case ablage(any OrdnerAblage)

    /// Ordner wählen, wechseln und vergessen ist möglich.
    var istWaehlbar: Bool {
        if case .gemerkt = self { true } else { false }
    }
}

/// Was `OrdnerQuelle.pruefe` über den Ordner herausfand.
enum OrdnerPruefung: Equatable {
    case keiner
    case erreichbar(pfad: String, url: URL?)
    case nichtErreichbar(meldung: String)
}

// MARK: - Anbindung

/// Engine und Quelle zusammen: Jeder Lauf öffnet den Zugriff auf den Ordner und
/// schließt ihn danach wieder.
@MainActor
final class OrdnerAbgleichAnbindung {
    let dienst: any OrdnerAbgleichDienst
    let quelle: OrdnerQuelle

    init(dienst: any OrdnerAbgleichDienst, quelle: OrdnerQuelle) {
        self.dienst = dienst
        self.quelle = quelle
    }

    var papierkorb: String { dienst.papierkorb }

    /// Führt `arbeit` mit der Ablage des Ordners aus; der Sicherheitsbereich ist
    /// währenddessen geöffnet.
    func mitAblage<T>(_ arbeit: (any OrdnerAblage) async throws -> T) async throws -> T {
        switch quelle {
        case .gemerkt(let zugriff):
            return try await zugriff.mitZugriff { ordner in try await arbeit(ordner.ablage) }
        case .fest(let url):
            let gestartet = url.startAccessingSecurityScopedResource()
            defer { if gestartet { url.stopAccessingSecurityScopedResource() } }
            return try await arbeit(OrdnerDateisystemAblage(url: url))
        case .ablage(let ablage):
            return try await arbeit(ablage)
        }
    }

    /// Prüft synchron, ob der Ordner erreichbar ist, und liest den Stand.
    func pruefe() -> (OrdnerPruefung, OrdnerStandStatus?) {
        switch quelle {
        case .gemerkt(let zugriff):
            guard zugriff.hatGespeichertenOrdner else { return (.keiner, nil) }
            do {
                let ordner = try zugriff.loeseOrdnerAuf()
                let gestartet = ordner.url.startAccessingSecurityScopedResource()
                defer { if gestartet { ordner.url.stopAccessingSecurityScopedResource() } }
                return pruefe(url: ordner.url)
            } catch {
                return (.nichtErreichbar(meldung: "\(error.localizedDescription) Bitte den Ordner neu wählen."), nil)
            }
        case .fest(let url):
            let gestartet = url.startAccessingSecurityScopedResource()
            defer { if gestartet { url.stopAccessingSecurityScopedResource() } }
            return pruefe(url: url)
        case .ablage(let ablage):
            return (.erreichbar(pfad: ablage.anzeigeName, url: nil), dienst.standStatus(fuer: ablage))
        }
    }

    private func pruefe(url: URL) -> (OrdnerPruefung, OrdnerStandStatus?) {
        let pfad = url.path(percentEncoded: false)
        var istOrdner: ObjCBool = false
        guard FileManager.default.fileExists(atPath: pfad, isDirectory: &istOrdner), istOrdner.boolValue else {
            return (.nichtErreichbar(meldung: "Der Ordner „\(pfad)“ ist nicht mehr vorhanden. Bitte den Ordner neu wählen."), nil)
        }
        return (.erreichbar(pfad: pfad, url: url), dienst.standStatus(fuer: OrdnerDateisystemAblage(url: url)))
    }

    /// Verwirft den Stand des aktuellen Ordners. Der Schlüssel des Stands ist der Pfad;
    /// der Ordner selbst wird dafür nicht geöffnet.
    func verwirfStand() throws {
        switch quelle {
        case .gemerkt(let zugriff):
            try dienst.verwirfStand(fuer: try zugriff.loeseOrdnerAuf().ablage)
        case .fest(let url):
            try dienst.verwirfStand(fuer: OrdnerDateisystemAblage(url: url))
        case .ablage(let ablage):
            try dienst.verwirfStand(fuer: ablage)
        }
    }

    func plane(fortschritt: OrdnerFortschrittMelder?) async throws -> OrdnerAbgleichPlan {
        try await mitAblage { ablage in try await dienst.plane(in: ablage, fortschritt: fortschritt) }
    }

    func wendeAn(plan: OrdnerAbgleichPlan, auswahl: Set<OrdnerKennung>, entscheidungen: OrdnerEntscheidungen,
                 fortschritt: OrdnerFortschrittMelder?) async throws -> OrdnerAnwendeErgebnis {
        try await mitAblage { ablage in
            try await dienst.wendeAn(plan: plan, auswahl: auswahl, entscheidungen: entscheidungen, in: ablage,
                                     fortschritt: fortschritt)
        }
    }

    func schreibe(fortschritt: OrdnerFortschrittMelder?) async throws -> OrdnerSchreibErgebnis {
        try await mitAblage { ablage in try await dienst.schreibe(in: ablage, fortschritt: fortschritt) }
    }
}
