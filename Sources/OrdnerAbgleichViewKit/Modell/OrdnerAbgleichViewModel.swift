//
//  OrdnerAbgleichViewModel.swift
//  OrdnerAbgleichViewKit
//
//  Zustand der Einstiegsansicht: Ordner wählen, wechseln und vergessen,
//  „Abgleichen…“ mit Vorschau, „In Ordner schreiben“, „Neu beginnen…“, Fortschritt,
//  Fehler und Ergebnis des letzten Laufs. Vorlage: MaterialOrganizer.
//

import Foundation
import Observation
import OrdnerAbgleichCoreKit

/// Zustand des Abgleichsordners.
enum OrdnerAbgleichOrdnerStatus: Equatable {
    /// Es ist kein Ordner gemerkt.
    case keiner
    /// Der Ordner ist erreichbar. `imAppContainer`: Er liegt im Container der App.
    case gewaehlt(pfad: String, imAppContainer: Bool)
    /// Ein Ordner ist gemerkt, lässt sich aber nicht öffnen.
    case nichtErreichbar(meldung: String)
}

/// Zustand und Abläufe des Ordner-Abgleichs einer App — für `OrdnerAbgleichAnsicht`.
///
/// Eine App braucht das ViewModel nur selbst, wenn mehrere Stellen denselben
/// Zustand zeigen sollen (z. B. Einstellungen und eine Schnellaktion): dann eine
/// Instanz halten und `OrdnerAbgleichAnsicht(viewModel:)` verwenden.
@Observable
public final class OrdnerAbgleichViewModel {

    private(set) var ordnerStatus: OrdnerAbgleichOrdnerStatus = .keiner
    /// „In Ordner schreiben“ oder das Planen für „Abgleichen…“ läuft.
    public private(set) var laeuft = false
    /// Stand des laufenden Abschnitts; `nil` vor der ersten Meldung.
    private(set) var fortschritt: OrdnerFortschritt?
    /// Die geöffnete Vorschau; `nil`, wenn keine offen ist.
    private(set) var vorschau: OrdnerAbgleichVorschauViewModel?
    /// Meldung nach „Abgleichen…“, wenn es nichts abzugleichen gibt. Sie gilt nur für den
    /// Moment der Prüfung: `erscheint()` und jeder Lauf verwerfen sie.
    private(set) var abgleichMeldung: String?
    /// Wann `abgleichMeldung` geprüft wurde.
    private(set) var abgleichMeldungZeitpunkt: Date?
    /// Ergebnis des letzten angewendeten Abgleichs in diesem App-Lauf.
    private(set) var letztesAnwendeErgebnis: OrdnerAnwendeErgebnis?
    /// Ergebnis des letzten Laufs „In Ordner schreiben“ in diesem App-Lauf.
    private(set) var letztesErgebnis: OrdnerSchreibErgebnis?
    private(set) var letzterLaufZeitpunkt: Date?
    private(set) var letzteDauer: Duration?
    /// Fehler beim Wählen, Planen oder Schreiben (deutsche Meldung).
    var fehlermeldung: String?
    /// Steuert den Ordnerdialog.
    var zeigtAuswahl = false
    var zeigtVergessenRueckfrage = false
    var zeigtNeuBeginnenRueckfrage = false
    /// Abgleichsstand des erreichbaren Ordners; `nil` ohne erreichbaren Ordner.
    private(set) var standStatus: OrdnerStandStatus?

    let anbindung: OrdnerAbgleichAnbindung
    private let appContainerPfade: [String]
    private let jetzt: () -> Date

    // MARK: - Initialisierer

    /// Abgleich mit einem vom Nutzer gewählten Ordner (Bookmark über `zugriff`).
    /// - Parameters:
    ///   - domaene: die Andockstelle der App.
    ///   - zugriff: merkt sich den Ordner; Standard: Bookmark in `UserDefaults`.
    ///   - standStore: Ablage der Abgleichsstände; Standard: Application Support.
    public convenience init<Domaene: OrdnerAbgleichDomaene>(
        domaene: Domaene,
        zugriff: any OrdnerZugriffProtocol = OrdnerZugriff(),
        standStore: any OrdnerAbgleichStandStoreProtocol = OrdnerAbgleichStandStore()
    ) {
        self.init(domaene: domaene, quelle: .gemerkt(zugriff), standStore: standStore)
    }

    /// Abgleich mit einem fest vorgegebenen Ordner, ohne Dateiauswahl — für die
    /// Prüfung im Simulator (DEBUG) und für Vorschauen. Fehlt der Ordner, wird er
    /// angelegt. „Ordner wählen“ und „Ordner vergessen“ gibt es dann nicht.
    public convenience init<Domaene: OrdnerAbgleichDomaene>(
        domaene: Domaene,
        festerOrdner: URL,
        standStore: any OrdnerAbgleichStandStoreProtocol = OrdnerAbgleichStandStore()
    ) {
        try? FileManager.default.createDirectory(at: festerOrdner, withIntermediateDirectories: true)
        self.init(domaene: domaene, quelle: .fest(festerOrdner), standStore: standStore)
    }

    /// Abgleich mit einer beliebigen Ablage, z. B. `OrdnerSpeicherAblage` in
    /// SwiftUI-Vorschauen. Keine Dateiauswahl.
    public convenience init<Domaene: OrdnerAbgleichDomaene>(
        domaene: Domaene,
        ablage: any OrdnerAblage,
        standStore: any OrdnerAbgleichStandStoreProtocol = OrdnerAbgleichStandStore()
    ) {
        self.init(domaene: domaene, quelle: .ablage(ablage), standStore: standStore)
    }

    convenience init<Domaene: OrdnerAbgleichDomaene>(
        domaene: Domaene, quelle: OrdnerQuelle, standStore: any OrdnerAbgleichStandStoreProtocol,
        jetzt: @escaping () -> Date = { .now }
    ) {
        let engine = OrdnerAbgleichEngine(domaene: domaene, standStore: standStore, jetzt: jetzt)
        self.init(anbindung: OrdnerAbgleichAnbindung(dienst: OrdnerEngineDienst(engine: engine), quelle: quelle),
                  jetzt: jetzt)
    }

    init(anbindung: OrdnerAbgleichAnbindung,
         appContainerPfade: [String] = OrdnerAbgleichViewModel.standardAppContainerPfade,
         jetzt: @escaping () -> Date = { .now }) {
        self.anbindung = anbindung
        self.appContainerPfade = appContainerPfade
        self.jetzt = jetzt
        aktualisiere()
    }

    /// Auf iOS (und als „Designed for iPad“ am Mac) ist das Home-Verzeichnis der App
    /// ihr Sandbox-Container.
    /// Eine macOS-App ohne Sandbox hat keinen Container.
    static var standardAppContainerPfade: [String] {
        let home = URL.homeDirectory.path(percentEncoded: false)
        #if os(macOS)
        return home.contains("/Library/Containers/") ? [home] : []
        #else
        return [home]
        #endif
    }

    // MARK: - Abgeleiteter Zustand

    /// Der Ordner lässt sich wählen, wechseln und vergessen (nicht bei festem Ordner).
    var ordnerIstWaehlbar: Bool { anbindung.quelle.istWaehlbar }

    var ordnerPfad: String? {
        if case .gewaehlt(let pfad, _) = ordnerStatus { return pfad }
        return nil
    }

    /// Ein Ordner ist gemerkt — erreichbar oder nicht. Steuert „Ordner vergessen“.
    var hatGemerktenOrdner: Bool { ordnerStatus != .keiner }

    var kannSchreiben: Bool { ordnerPfad != nil && !laeuft }

    var kannAbgleichen: Bool { kannSchreiben && vorschau == nil }

    var kannNeuBeginnen: Bool {
        guard !laeuft, vorschau == nil, let standStatus else { return false }
        return standStatus != .keiner
    }

    var standAnzeige: String? { standStatus.map(OrdnerVorschauText.stand) }

    var fortschrittText: String? {
        guard laeuft else { return nil }
        return fortschritt.map(OrdnerVorschauText.fortschritt) ?? "Bestand wird gelesen …"
    }

    var fortschrittAnteil: Double? { laeuft ? OrdnerVorschauText.anteil(fortschritt) : nil }

    /// Zeitpunkt und Dauer des letzten Laufs als eine Zeile.
    var letzterLaufText: String? {
        guard let zeitpunkt = letzterLaufZeitpunkt else { return nil }
        var text = zeitpunkt.formatted(date: .abbreviated, time: .standard)
        if let dauer = letzteDauer {
            let sekunden = Double(dauer.components.seconds) + Double(dauer.components.attoseconds) / 1e18
            text += " · \(sekunden.formatted(.number.precision(.fractionLength(1)))) s"
        }
        return text
    }

    /// Eine Zeile zum Zustand, z. B. für eine Schnellaktion: laufender Abgleich,
    /// fehlender oder nicht erreichbarer Ordner, letzter Lauf oder gemerkter Stand.
    public var statusZeile: String {
        if let fortschrittText { return fortschrittText }
        switch ordnerStatus {
        case .keiner: return "Kein Ordner gewählt"
        case .nichtErreichbar: return "Ordner nicht erreichbar"
        case .gewaehlt: break
        }
        if let letzterLaufText { return "Letzter Lauf: \(letzterLaufText)" }
        switch standStatus {
        case .geladen(let zeitpunkt): return "Letzter Lauf: \(zeitpunkt.formatted(date: .abbreviated, time: .shortened))"
        case .unbrauchbar: return "Gemerkter Stand unbrauchbar"
        case .keiner, nil: return "Noch kein Abgleich"
        }
    }

    /// Aufschlüsselung „Unangetastet“ des letzten Schreiblaufs, in fester Reihenfolge.
    var unangetastetAufschluesselung: [(grund: OrdnerUnangetastetGrund, anzahl: Int)] {
        guard let ergebnis = letztesErgebnis, ergebnis.unangetastet > 0 else { return [] }
        return ergebnis.unangetastetNachGrund.filter { $0.value > 0 }.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    /// Übersprungene Zeilen als „Titel: Grund“.
    var uebersprungenTexte: [String] {
        (letztesAnwendeErgebnis?.eingelesen.uebersprungen ?? []).map { "\($0.titel): \($0.grund)" }
    }

    /// Offen gebliebene Zeilen in Klartext; `nil`, wenn nichts offen blieb.
    var offenGebliebenText: String? {
        guard let e = letztesAnwendeErgebnis else { return nil }
        var teile: [String] = []
        if e.offeneKonflikte > 0 { teile.append(OrdnerVorschauText.anzahl(e.offeneKonflikte, ("Konflikt", "Konflikte"))) }
        if e.offeneLoeschungen > 0 { teile.append(OrdnerVorschauText.anzahl(e.offeneLoeschungen, ("Löschung", "Löschungen"))) }
        if e.abgelehnt > 0 { teile.append("\(e.abgelehnt) abgelehnt") }
        if e.nichtAusgewaehlt > 0 { teile.append("\(e.nichtAusgewaehlt) nicht ausgewählt") }
        return teile.isEmpty ? nil : teile.joined(separator: ", ") + " — unangetastet geblieben."
    }

    /// Dateien, die der Lauf in den Papierkorb-Ordner gelegt hat, sortiert.
    var papierkorbPfade: [String] {
        guard let h = letztesAnwendeErgebnis?.hinaus else { return [] }
        return (h.entfernt + h.imOrdnerEntfernt + h.gesichert).sorted()
    }

    /// Hinweise aus Einlesen und Hinausschreiben.
    var anwendeHinweise: [String] {
        guard let e = letztesAnwendeErgebnis else { return [] }
        return e.hinweise + e.hinaus.hinweise
    }

    var papierkorb: String { anbindung.papierkorb }

    // MARK: - Ordner

    /// Prüft den Ordner erneut und liest seinen Stand.
    public func aktualisiere() {
        let (pruefung, stand) = anbindung.pruefe()
        standStatus = stand
        switch pruefung {
        case .keiner:
            ordnerStatus = .keiner
        case .erreichbar(let pfad, let url):
            let imContainer = url != nil && Self.liegt(pfad, inEinemVon: appContainerPfade) && ordnerIstWaehlbar
            ordnerStatus = .gewaehlt(pfad: pfad, imAppContainer: imContainer)
        case .nichtErreichbar(let meldung):
            ordnerStatus = .nichtErreichbar(meldung: meldung)
        }
    }

    /// Die Einstiegsansicht erscheint (auch nach der Rückkehr aus einer anderen Seite):
    /// Ordner und Stand neu lesen. Die Meldung „stimmen überein“ eines früheren Abgleichs
    /// ist dann womöglich überholt und entfällt; „Abgleichen…“ prüft neu.
    func erscheint() {
        guard !laeuft else { return }
        aktualisiere()
        if vorschau == nil {
            abgleichMeldung = nil
            abgleichMeldungZeitpunkt = nil
        }
    }

    /// Ergebnis des Ordnerdialogs: Ordner merken. Das Ergebnis eines früheren Laufs
    /// gehörte zum alten Ordner und wird verworfen.
    func ordnerGewaehlt(_ ergebnis: Result<URL, any Error>) {
        guard case .gemerkt(let zugriff) = anbindung.quelle else { return }
        do {
            try zugriff.merkeOrdner(try ergebnis.get())
            fehlermeldung = nil
            vergissLetztenLauf()
        } catch {
            fehlermeldung = error.localizedDescription
        }
        aktualisiere()
    }

    /// Vergisst den Ordner und verwirft seinen Abgleichsstand (die Stand-Datei wird
    /// beiseitegelegt). Die Dateien im Ordner bleiben unberührt.
    func vergiss() {
        guard case .gemerkt(let zugriff) = anbindung.quelle, !laeuft else { return }
        var fehler: String?
        if ordnerPfad != nil {
            do {
                try anbindung.verwirfStand()
            } catch {
                fehler = "Der Abgleichsstand konnte nicht verworfen werden: \(error.localizedDescription)"
            }
        }
        zugriff.vergiss()
        fehlermeldung = fehler
        vergissLetztenLauf()
        aktualisiere()
    }

    /// „Neu beginnen…“: verwirft den Stand. Danach gilt beim nächsten Abgleich alles,
    /// was auf beiden Seiten verschieden ist, als Konflikt.
    func beginneNeu() {
        guard kannNeuBeginnen else { return }
        do {
            try anbindung.verwirfStand()
            fehlermeldung = nil
            abgleichMeldung = nil
        } catch {
            fehlermeldung = "Der Abgleichsstand konnte nicht verworfen werden: \(error.localizedDescription)"
        }
        aktualisiere()
    }

    private func vergissLetztenLauf() {
        letztesErgebnis = nil
        letztesAnwendeErgebnis = nil
        letzterLaufZeitpunkt = nil
        letzteDauer = nil
        abgleichMeldung = nil
        abgleichMeldungZeitpunkt = nil
    }

    // MARK: - Abgleichen

    /// Rechnet den Plan und öffnet die Vorschau. Ist alles unverändert, gibt es statt
    /// einer leeren Vorschau eine kurze Meldung.
    func starteAbgleich() async {
        guard kannAbgleichen else { return }
        beginneLauf()
        defer { beendeLauf() }
        try? await Task.sleep(for: .milliseconds(30))
        do {
            let plan = try await anbindung.plane(fortschritt: melder)
            if plan.alleUnveraendert {
                aktualisiere()
                abgleichMeldung = Self.leererPlanMeldung(plan)
                abgleichMeldungZeitpunkt = jetzt()
                return
            }
            vorschau = OrdnerAbgleichVorschauViewModel(plan: plan, anbindung: anbindung) { [weak self] ergebnis, dauer in
                self?.anwendenBeendet(ergebnis, dauer: dauer)
            }
        } catch {
            fehlermeldung = error.localizedDescription
            aktualisiere()
        }
    }

    /// Schließt die Vorschau ohne anzuwenden; während des Anwendens nicht möglich.
    func schliesseVorschau() {
        guard vorschau?.laeuft != true else { return }
        vorschau = nil
    }

    private func anwendenBeendet(_ ergebnis: OrdnerAnwendeErgebnis, dauer: Duration) {
        letztesErgebnis = nil
        letztesAnwendeErgebnis = ergebnis
        letzteDauer = dauer
        letzterLaufZeitpunkt = jetzt()
        vorschau = nil
        aktualisiere()
    }

    static func leererPlanMeldung(_ plan: OrdnerAbgleichPlan) -> String {
        var text = "Ordner und Bestand stimmen überein — es gibt nichts abzugleichen (\(OrdnerVorschauText.anzahl(plan.anzahlBestandsobjekte, ("Objekt", "Objekte"))))."
        if !plan.nichtZugeordnet.isEmpty {
            text += " \(OrdnerAbgleichVorschauViewModel.nichtZugeordnetSatz(plan.nichtZugeordnet.count))."
        }
        for hinweis in plan.hinweise { text += " " + hinweis }
        return text
    }

    // MARK: - Schreiben

    /// „In Ordner schreiben“: schreibt hinaus, was der Plan nicht schützt.
    func schreibeInOrdner() async {
        guard kannSchreiben else { return }
        beginneLauf()
        defer { beendeLauf() }
        try? await Task.sleep(for: .milliseconds(30))
        let uhr = ContinuousClock()
        let start = uhr.now
        do {
            let ergebnis = try await anbindung.schreibe(fortschritt: melder)
            letzteDauer = uhr.now - start
            letztesErgebnis = ergebnis
            letztesAnwendeErgebnis = nil
            letzterLaufZeitpunkt = jetzt()
            aktualisiere()
        } catch {
            fehlermeldung = error.localizedDescription
            aktualisiere()
        }
    }

    // MARK: - Lauf

    private func beginneLauf() {
        laeuft = true
        fortschritt = nil
        fehlermeldung = nil
        abgleichMeldung = nil
        abgleichMeldungZeitpunkt = nil
    }

    private func beendeLauf() {
        laeuft = false
        fortschritt = nil
    }

    private var melder: OrdnerFortschrittMelder {
        { [weak self] stand in
            Task { @MainActor in self?.uebernimm(stand) }
        }
    }

    private func uebernimm(_ stand: OrdnerFortschritt) {
        guard laeuft else { return }
        if let bisher = fortschritt, bisher.abschnitt == stand.abschnitt, bisher.gesamt == stand.gesamt,
           bisher.erledigt >= stand.erledigt { return }
        fortschritt = stand
    }

    // MARK: - Hilfen

    /// `pfad` liegt in einer der Wurzeln (oder ist eine davon); symbolische Links
    /// werden aufgelöst.
    static func liegt(_ pfad: String, inEinemVon wurzeln: [String]) -> Bool {
        let ziel = normalisiert(pfad)
        return wurzeln.contains { wurzel in
            let basis = normalisiert(wurzel)
            guard !basis.isEmpty, basis != "/" else { return false }
            return ziel == basis || ziel.hasPrefix(basis + "/")
        }
    }

    private static func normalisiert(_ pfad: String) -> String {
        var ergebnis = URL(filePath: pfad).standardizedFileURL.resolvingSymlinksInPath().path(percentEncoded: false)
        while ergebnis.count > 1, ergebnis.hasSuffix("/") { ergebnis.removeLast() }
        return ergebnis
    }
}
