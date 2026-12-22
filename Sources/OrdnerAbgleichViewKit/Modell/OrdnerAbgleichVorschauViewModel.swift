//
//  OrdnerAbgleichVorschauViewModel.swift
//  OrdnerAbgleichViewKit
//
//  Vorschau des Abgleichs: Plan in Gruppen, Auswahl der „herein“-Zeilen,
//  Entscheidungen je Konflikt- und Löschzeile, Sammelaktionen, Bestätigung vor
//  Unwiderruflichem, zweite Bestätigung bei der Massenlösch-Warnung, Anwenden mit
//  Fortschritt, „Plan veraltet“ mit Neuberechnen (Regeln R2, R5, R6 in
//  `docs/referenz/ordner-abgleich.md`). Vorlage: MaterialOrganizer.
//
//  Für zehntausende Zeilen: Gruppen, Zuordnung und Zähler werden einmal je Plan
//  bzw. je Änderung gerechnet, nie im `body`.
//

import Foundation
import Observation
import OrdnerAbgleichCoreKit

/// Zustand der Fußleiste der Vorschau.
nonisolated enum OrdnerVorschauFusszeile: Sendable, Equatable {
    /// Anwenden oder Neuberechnen läuft.
    case fortschritt(String)
    /// `planVeraltet`: Meldung, Knopf „Neu berechnen“.
    case veraltet(String)
    /// Anderer Fehler; der Knopf bleibt „Anwenden“.
    case fehler(String)
    /// Klartext, was beim Anwenden geschieht.
    case erklaerung(String)
}

@Observable
final class OrdnerAbgleichVorschauViewModel {

    /// Ab so vielen Zeilen zeigt „Wird hinausgeschrieben“ nur Zähler je Art und die
    /// Liste aufklappbar.
    static let hinausKompaktAb = 50
    /// Gruppen mit mehr Zeilen beginnen eingeklappt.
    static let eingeklapptAb = 500

    private(set) var plan: OrdnerAbgleichPlan
    /// Gewählte „herein“-Zeilen.
    private(set) var auswahl: Set<OrdnerKennung>
    /// Entscheidungen zu Konflikten und Löschungen; ohne Eintrag bleibt die Zeile unangetastet.
    private(set) var entscheidungen: [OrdnerKennung: OrdnerEntscheidung] = [:]
    /// „In der App löschen“ bei Massenlösch-Warnung: wartet auf die zweite, ausdrückliche Bestätigung.
    var ausstehendeLoeschung: OrdnerKennung?
    /// Die Bestätigung vor dem Anwenden wird gezeigt.
    var zeigtBestaetigung = false
    /// Die Bestätigung wurde erteilt; gilt für genau einen Lauf.
    private var bestaetigungErteilt = false
    /// Eingeklappte Gruppen.
    private(set) var eingeklappt: Set<OrdnerVorschauGruppe> = []
    /// Zeile, deren Detail gezeigt wird.
    var detailKennung: OrdnerKennung?
    /// Die lange Liste „Wird hinausgeschrieben“ ist aufgeklappt.
    var hinausListeOffen = false
    /// Die Untergruppe „Als Folge abgelehnt“ ist aufgeklappt (Standard: eingeklappt).
    var folgeListeOffen = false

    /// Anwenden oder Neuberechnen läuft — die Vorschau ist gesperrt.
    private(set) var laeuft = false
    private(set) var laufText: String?
    private(set) var fortschritt: OrdnerFortschritt?
    var fehlermeldung: String?
    /// Die Engine meldete `planVeraltet`; angeboten wird „Neu berechnen“.
    private(set) var istVeraltet = false

    // Vorberechnet je Plan (nie im `body`).
    /// Nicht leere Gruppen in der Reihenfolge der Anzeige.
    private(set) var gruppen: [OrdnerVorschauGruppe] = []
    private var zeilenJeGruppe: [OrdnerVorschauGruppe: [OrdnerPlanZeile]] = [:]
    private var gruppeJeKennung: [OrdnerKennung: OrdnerVorschauGruppe] = [:]
    /// Abgelehnte Zeilen mit eigenem Grund bzw. nur als Folge anderer Ablehnungen (R14).
    private(set) var ursaechlicheAblehnungen: [OrdnerPlanZeile] = []
    private(set) var folgeAblehnungen: [OrdnerPlanZeile] = []
    private var index: [OrdnerKennung: Int] = [:]
    private var moeglichJeKennung: [OrdnerKennung: [OrdnerEntscheidung]] = [:]
    private var sammelJeGruppe: [OrdnerVorschauGruppe: [OrdnerEntscheidung]] = [:]
    // Fortgeschrieben je Änderung.
    private var ausgewaehltJeGruppe: [OrdnerVorschauGruppe: Int] = [:]
    private var entschiedenJeGruppe: [OrdnerVorschauGruppe: Int] = [:]
    /// Zeilen, die bei der aktuellen Auswahl und den Entscheidungen nicht übernommen
    /// würden (R17) — fortgeschrieben je Änderung.
    private(set) var nichtUebernommen: [OrdnerKennung: OrdnerNichtUebernommen] = [:]
    /// Der Plan hat Zeilen mit `haengtAn` (sonst entfällt die Vorhersage).
    private var hatAbhaengigkeiten = false

    private let anbindung: OrdnerAbgleichAnbindung
    private let beendet: (OrdnerAnwendeErgebnis, Duration) -> Void

    /// - Parameter beendet: nach erfolgreichem Anwenden, mit Ergebnis und Dauer; der
    ///   Aufrufer schließt die Vorschau.
    init(plan: OrdnerAbgleichPlan, anbindung: OrdnerAbgleichAnbindung,
         beendet: @escaping (OrdnerAnwendeErgebnis, Duration) -> Void) {
        self.plan = plan
        self.auswahl = plan.standardAuswahl
        self.anbindung = anbindung
        self.beendet = beendet
        ordne()
        eingeklappt = Set(gruppen.filter { anzahl($0) > Self.eingeklapptAb })
    }

    /// Name des Papierkorb-Ordners.
    var papierkorb: String { anbindung.papierkorb }

    // MARK: - Vorberechnung

    private func ordne() {
        var jeGruppe: [OrdnerVorschauGruppe: [OrdnerPlanZeile]] = [:]
        var gruppeJe: [OrdnerKennung: OrdnerVorschauGruppe] = [:]
        var idx: [OrdnerKennung: Int] = [:]
        var moeglich: [OrdnerKennung: [OrdnerEntscheidung]] = [:]
        var sammel: [OrdnerVorschauGruppe: Set<OrdnerEntscheidung>] = [:]
        for (i, zeile) in plan.zeilen.enumerated() {
            idx[zeile.kennung] = i
            guard let gruppe = OrdnerVorschauGruppe.gruppe(von: zeile.einordnung) else { continue }
            jeGruppe[gruppe, default: []].append(zeile)
            gruppeJe[zeile.kennung] = gruppe
            let angeboten = OrdnerEntscheidung.moeglich(fuer: zeile, in: plan)
            if !angeboten.isEmpty {
                moeglich[zeile.kennung] = angeboten
                sammel[gruppe, default: []].formUnion(angeboten)
            }
        }
        // Abgelehnt: ursächliche zuerst, Folge-Ablehnungen dahinter (eigene Untergruppe).
        let abgelehnt = jeGruppe[.abgelehnt] ?? []
        ursaechlicheAblehnungen = abgelehnt.filter { !$0.istFolgeAblehnung }
        folgeAblehnungen = abgelehnt.filter(\.istFolgeAblehnung)
        if !abgelehnt.isEmpty { jeGruppe[.abgelehnt] = ursaechlicheAblehnungen + folgeAblehnungen }
        zeilenJeGruppe = jeGruppe
        gruppeJeKennung = gruppeJe
        index = idx
        moeglichJeKennung = moeglich
        sammelJeGruppe = sammel.mapValues { angeboten in OrdnerEntscheidung.allCases.filter { angeboten.contains($0) } }
        gruppen = OrdnerVorschauGruppe.allCases.filter { jeGruppe[$0]?.isEmpty == false }
        hatAbhaengigkeiten = plan.zeilen.contains { !$0.haengtAn.isEmpty }
        zaehleAuswahl()
        zaehleEntscheidungen()
    }

    /// Rechnet nach jeder Änderung der Auswahl oder einer Entscheidung neu, was nicht
    /// übernommen würde (R17).
    private func sageVoraus() {
        guard hatAbhaengigkeiten else {
            if !nichtUebernommen.isEmpty { nichtUebernommen = [:] }
            return
        }
        let gueltig = gueltigeEntscheidungen
        var einzulesen = auswahl
        var geloescht = Set<OrdnerKennung>()
        for (kennung, entscheidung) in gueltig {
            switch entscheidung {
            case .ordnerUebernehmen, .wiederEinlesen: einzulesen.insert(kennung)
            case .inAppLoeschen: geloescht.insert(kennung)
            default: break
            }
        }
        nichtUebernommen = plan.nichtUebernommen(einzulesen: einzulesen, geloescht: geloescht)
    }

    /// Hinweis an der Zeile: „Wird nicht übernommen, solange …“; `nil`, wenn sie übernommen wird.
    func nichtUebernommenHinweis(_ kennung: OrdnerKennung) -> String? {
        nichtUebernommen[kennung]?.grund
    }

    private func zaehleAuswahl() {
        var zaehler: [OrdnerVorschauGruppe: Int] = [:]
        for kennung in auswahl { if let gruppe = gruppeJeKennung[kennung] { zaehler[gruppe, default: 0] += 1 } }
        ausgewaehltJeGruppe = zaehler
        sageVoraus()
    }

    private func zaehleEntscheidungen() {
        var zaehler: [OrdnerVorschauGruppe: Int] = [:]
        for kennung in entscheidungen.keys { if let gruppe = gruppeJeKennung[kennung] { zaehler[gruppe, default: 0] += 1 } }
        entschiedenJeGruppe = zaehler
        sageVoraus()
    }

    // MARK: - Gruppen

    func zeilen(in gruppe: OrdnerVorschauGruppe) -> [OrdnerPlanZeile] { zeilenJeGruppe[gruppe] ?? [] }

    func anzahl(_ gruppe: OrdnerVorschauGruppe) -> Int { zeilenJeGruppe[gruppe]?.count ?? 0 }

    func istEingeklappt(_ gruppe: OrdnerVorschauGruppe) -> Bool { eingeklappt.contains(gruppe) }

    func klappe(_ gruppe: OrdnerVorschauGruppe) {
        if eingeklappt.contains(gruppe) { eingeklappt.remove(gruppe) } else { eingeklappt.insert(gruppe) }
    }

    /// „Wird hinausgeschrieben“ zeigt nur Zähler je Art, die Liste aufklappbar.
    var hinausIstKompakt: Bool { anzahl(.hinaus) > Self.hinausKompaktAb }

    /// Zähler je Art (Objektart der App) für „Wird hinausgeschrieben“, nach Rang.
    var hinausZaehler: [(art: String, anzahl: Int)] {
        var zaehler: [OrdnerArt: Int] = [:]
        for zeile in zeilen(in: .hinaus) { zaehler[zeile.art, default: 0] += 1 }
        return zaehler
            .sorted { (plan.darstellung($0.key).rang, $0.key.rawValue) < (plan.darstellung($1.key).rang, $1.key.rawValue) }
            .map { (plan.darstellung($0.key).mehrzahl, $0.value) }
    }

    /// Zähler im Kopf.
    var kopfZaehler: [(gruppe: OrdnerVorschauGruppe, anzahl: Int)] {
        gruppen.map { ($0, anzahl($0)) }
    }

    /// Zählertext im Kopf einer Gruppe: „2 von 5“ (herein), „1 von 3 entschieden“, „7“.
    func zaehlerText(_ gruppe: OrdnerVorschauGruppe) -> String {
        let n = anzahl(gruppe)
        if gruppe.istHerein { return "\(anzahlAusgewaehlt(in: gruppe)) von \(n)" }
        if !sammelEntscheidungen(gruppe).isEmpty { return "\(anzahlEntschieden(in: gruppe)) von \(n) entschieden" }
        if gruppe == .abgelehnt, !folgeAblehnungen.isEmpty {
            return "\(ursaechlicheAblehnungen.count) + \(folgeAblehnungen.count) als Folge"
        }
        return "\(n)"
    }

    /// Stand des letzten Abgleichs als Satz.
    var standText: String {
        if let verworfen = plan.standVerworfen {
            return "Der Ordner ist leer — der Stand vom \(verworfen.formatted(date: .abbreviated, time: .shortened)) wurde verworfen, verglichen wird ohne Stand."
        }
        return switch plan.stand {
        case .keiner: "Noch kein Abgleich mit diesem Ordner — verglichen wird ohne Stand."
        case .geladen(let zeitpunkt): "Letzter Abgleich am \(zeitpunkt.formatted(date: .abbreviated, time: .shortened))."
        case .unbrauchbar(let grund): "Stand unbrauchbar: \(grund)"
        }
    }

    var standIstUnbrauchbar: Bool {
        if case .unbrauchbar = plan.stand { true } else { false }
    }

    /// Neubeginn: Der Ordner war leer, der Stand wurde verworfen.
    var neubeginnHinweis: String? {
        plan.standVerworfen.map(OrdnerNeubeginn.hinweis(standVom:))
    }

    /// Warnung, wenn ein großer Teil der Objekte im Ordner fehlt.
    var loeschWarnung: String? { plan.loeschWarnung }

    /// Hinweise des Plans (ohne den Neubeginn, der oben steht) und Dateien ohne Objekt.
    var hinweise: [String] {
        var liste = plan.hinweise.filter { $0 != neubeginnHinweis }
        if !plan.nichtZugeordnet.isEmpty {
            let beispiele = plan.nichtZugeordnet.prefix(5).joined(separator: ", ")
            let rest = plan.nichtZugeordnet.count > 5 ? " …" : ""
            liste.append("\(Self.nichtZugeordnetSatz(plan.nichtZugeordnet.count)): \(beispiele)\(rest)")
        }
        return liste
    }

    /// „1 Datei im Ordner gehört zu keinem Objekt und bleibt liegen“ bzw. Mehrzahl.
    static func nichtZugeordnetSatz(_ n: Int) -> String {
        n == 1
            ? "1 Datei im Ordner gehört zu keinem Objekt und bleibt liegen"
            : "\(n) Dateien im Ordner gehören zu keinem Objekt und bleiben liegen"
    }

    /// Titel der Untergruppe „Als Folge abgelehnt“.
    var folgeTitel: String {
        "Als Folge abgelehnt (\(folgeAblehnungen.count))"
    }

    /// Erklärung der Untergruppe „Als Folge abgelehnt“.
    static let folgeErklaerung = "Diese Objekte sind für sich in Ordnung, hängen aber an einem oben abgelehnten Objekt. Wird die Ursache behoben, kommen sie beim nächsten Abgleich mit."

    // MARK: - Zeilen

    func zeile(_ kennung: OrdnerKennung) -> OrdnerPlanZeile? {
        index[kennung].map { plan.zeilen[$0] }
    }

    func darstellung(_ zeile: OrdnerPlanZeile) -> OrdnerArtDarstellung { plan.darstellung(zeile.art) }

    func status(_ zeile: OrdnerPlanZeile) -> String { OrdnerVorschauText.status(zeile.einordnung) }

    func ton(_ zeile: OrdnerPlanZeile) -> OrdnerVorschauTon { OrdnerVorschauText.ton(zeile.einordnung) }

    /// Pfad der Zeile in Kurzform; voll im Detail.
    func pfad(_ zeile: OrdnerPlanZeile) -> String? { OrdnerVorschauText.pfad(zeile).map(OrdnerVorschauText.kurzPfad) }

    func kurzfassung(_ zeile: OrdnerPlanZeile) -> String? {
        switch zeile.einordnung {
        case .abgelehnt(let grund): grund
        case .hinaus(.wiederherstellen):
            "fehlt im Ordner: " + zeile.wiederherzustellen.map(OrdnerVorschauText.kurzPfad).joined(separator: ", ")
        case .aussenGeloescht, .inAppGeloescht: loeschHinweise(zeile).first
        case .herein(.verschoben), .herein(.verschobenUndGeaendert): OrdnerVorschauText.kurzfassungVerschoben(zeile.differenz)
        default: OrdnerVorschauText.kurzfassung(zeile.differenz, istNeu: zeile.einordnung == .herein(.neu))
        }
    }

    func zeigeDetail(_ kennung: OrdnerKennung) { detailKennung = kennung }

    /// Erklärung zur Zeile im Detail: Bedeutung der Gruppe und Besonderheiten.
    func detailHinweise(_ zeile: OrdnerPlanZeile) -> [String] {
        var hinweise: [String] = []
        if let gruppe = gruppeJeKennung[zeile.kennung] {
            hinweise.append(gruppe.hinweis(papierkorb: papierkorb))
        }
        if zeile.istFolgeAblehnung {
            let ursachen = zeile.folgeVon.map { kennung in
                self.zeile(kennung).map { "\(darstellung($0).bezeichnung) „\($0.titel)“" } ?? kennung.text
            }
            hinweise.append("Nur als Folge abgelehnt — hängt an \(OrdnerVorschauText.aufzaehlung(ursachen)). Wird die Ursache behoben, kommt die Zeile beim nächsten Abgleich mit.")
        }
        if let grund = nichtUebernommenHinweis(zeile.kennung) {
            hinweise.append(grund + " Ändert sich die Entscheidung, kommt die Zeile mit; sonst bleibt sie unangetastet und steht im Ergebnis unter „Übersprungen“.")
        }
        if !zeile.wiederherzustellen.isEmpty {
            hinweise.append("Im Ordner \(zeile.wiederherzustellen.count == 1 ? "fehlt" : "fehlen") \(OrdnerVorschauText.aufzaehlung(zeile.wiederherzustellen.map { "„\($0)“" })); die App schreibt sie wieder hinaus. Die übrigen Dateien sind unverändert.")
        }
        if zeile.ohneKennung {
            hinweise.append("Die Datei hat keine Kennung. Die App vergibt sie beim Einlesen und schreibt sie zurück.")
        }
        if zeile.ueberschreibtAussen {
            hinweise.append("Im Ordner wurde zugleich etwas geändert, das die App nicht einliest; das Hinausschreiben überschreibt es.")
        }
        if case .hinaus(.umbenennen) = zeile.einordnung {
            hinweise.append("Inhalt gleich, aber Ordner bzw. Datei wurden außen umbenannt. Die App verschiebt sie zurück an ihren Namen.")
        }
        if case .konflikt = zeile.einordnung {
            hinweise.append("Beide Fassungen stehen unten: je Feld und Text oben die der \(Self.altSeite), unten die im \(Self.neuSeite).")
        }
        hinweise += loeschHinweise(zeile)
        return hinweise
    }

    /// Bezeichnungen der beiden Seiten einer Differenz.
    static let altSeite = "App"
    static let neuSeite = "Ordner"

    // MARK: - Entscheidungen

    /// Die Entscheidungen, die die Zeile anbietet; leer, wenn sie keine braucht.
    func moeglicheEntscheidungen(_ zeile: OrdnerPlanZeile) -> [OrdnerEntscheidung] {
        moeglichJeKennung[zeile.kennung] ?? []
    }

    /// Warum die Vorprüfung der App eine Entscheidung der Zeile sperrt, z. B.
    /// „„Ordner übernehmen“ ist nicht möglich: …“; `nil` ohne Sperre.
    func sperrHinweis(_ zeile: OrdnerPlanZeile) -> String? {
        guard let grund = zeile.sperrGrund, let gesperrt = OrdnerEntscheidung.gesperrte(fuer: zeile) else { return nil }
        return "„\(gesperrt.titel)“ ist nicht möglich: \(grund)"
    }

    func entscheidung(_ kennung: OrdnerKennung) -> OrdnerEntscheidung? { entscheidungen[kennung] }

    /// Beschriftung des Auswahlmenüs einer Zeile.
    func entscheidungsTitel(_ kennung: OrdnerKennung) -> String {
        entscheidung(kennung)?.titel ?? Self.offenTitel
    }

    static let offenTitel = "Offen lassen"
    /// Erklärung einer Zeile ohne Entscheidung — sichtbar an der Zeile und im Detail.
    static let offenErklaerung = "Ohne Entscheidung bleibt die Zeile in App und Ordner unangetastet."

    /// Erklärung der gewählten Entscheidung (oder der offenen Zeile).
    func entscheidungsErklaerung(_ kennung: OrdnerKennung) -> String {
        entscheidung(kennung)?.erklaerung(papierkorb: papierkorb) ?? Self.offenErklaerung
    }

    /// Setzt die Entscheidung einer Zeile; `nil` lässt sie offen. „In der App löschen“
    /// verlangt bei der Massenlösch-Warnung erst die zweite Bestätigung.
    func entscheide(_ kennung: OrdnerKennung, _ neu: OrdnerEntscheidung?) {
        guard !laeuft, let zeile = self.zeile(kennung) else { return }
        guard let neu else {
            setzeEntscheidung(kennung, nil)
            return
        }
        guard moeglicheEntscheidungen(zeile).contains(neu) else { return }
        if neu == .inAppLoeschen, plan.loeschWarnung != nil, entscheidungen[kennung] != .inAppLoeschen {
            ausstehendeLoeschung = kennung
            return
        }
        setzeEntscheidung(kennung, neu)
    }

    private func setzeEntscheidung(_ kennung: OrdnerKennung, _ neu: OrdnerEntscheidung?) {
        let vorher = entscheidungen[kennung]
        entscheidungen[kennung] = neu
        guard let gruppe = gruppeJeKennung[kennung] else { return }
        if vorher == nil, neu != nil { entschiedenJeGruppe[gruppe, default: 0] += 1 }
        if vorher != nil, neu == nil { entschiedenJeGruppe[gruppe, default: 0] -= 1 }
        sageVoraus()
    }

    /// Zweite Bestätigung erteilt: „In der App löschen“ gilt.
    func bestaetigeAusstehendeLoeschung() {
        guard let kennung = ausstehendeLoeschung else { return }
        ausstehendeLoeschung = nil
        guard !laeuft, let zeile = self.zeile(kennung), moeglicheEntscheidungen(zeile).contains(.inAppLoeschen) else { return }
        setzeEntscheidung(kennung, .inAppLoeschen)
    }

    func verwirfAusstehendeLoeschung() { ausstehendeLoeschung = nil }

    /// Text der zweiten Bestätigung, mit der Zahl der fehlenden Objekte.
    var ausstehendeLoeschungText: String? {
        guard let kennung = ausstehendeLoeschung, let zeile = self.zeile(kennung) else { return nil }
        let fehlen = anzahl(.aussenGeloescht)
        let bisher = entscheidungen.values.filter { $0 == .inAppLoeschen }.count
        var text = "Im Ordner fehlen \(OrdnerVorschauText.anzahl(fehlen, ("Objekt", "Objekte"))) — womöglich wurde der Ordner geleert oder ersetzt. \(darstellung(zeile).bezeichnung) „\(zeile.titel)“ wird in der App gelöscht; das lässt sich nicht rückgängig machen."
        if bisher > 0 { text += " Bisher zum Löschen bestätigt: \(bisher)." }
        return text
    }

    /// Sammelaktionen einer Gruppe: die Entscheidungen, die mindestens eine Zeile anbietet.
    func sammelEntscheidungen(_ gruppe: OrdnerVorschauGruppe) -> [OrdnerEntscheidung] {
        sammelJeGruppe[gruppe] ?? []
    }

    /// „Alle: In der App löschen“ ist bei der Massenlösch-Warnung gesperrt.
    func kannSammeln(_ entscheidung: OrdnerEntscheidung) -> Bool {
        !(entscheidung == .inAppLoeschen && plan.loeschWarnung != nil)
    }

    /// Setzt die Entscheidung für alle Zeilen der Gruppe, die sie anbieten; `nil`
    /// lässt alle offen.
    func entscheideAlle(_ gruppe: OrdnerVorschauGruppe, _ neu: OrdnerEntscheidung?) {
        guard !laeuft else { return }
        if let neu, !kannSammeln(neu) { return }
        for zeile in zeilen(in: gruppe) {
            if let neu {
                if moeglicheEntscheidungen(zeile).contains(neu) { entscheidungen[zeile.kennung] = neu }
            } else {
                entscheidungen.removeValue(forKey: zeile.kennung)
            }
        }
        zaehleEntscheidungen()
    }

    func anzahlEntschieden(in gruppe: OrdnerVorschauGruppe) -> Int { entschiedenJeGruppe[gruppe] ?? 0 }

    static let sammelTitel = "Alle entscheiden"

    /// Hinweise zu einer Löschzeile: zugleich geändert, verwendet in, enthält.
    func loeschHinweise(_ zeile: OrdnerPlanZeile) -> [String] {
        var hinweise: [String] = []
        switch zeile.einordnung {
        case .aussenGeloescht(let appGeaendert):
            if appGeaendert {
                hinweise.append("In der App seit dem letzten Abgleich geändert — „In der App löschen“ verwirft auch diese Änderung.")
            }
            let bleibende = zeile.verwendetIn.filter { entscheidungen[$0.objekt] != .inAppLoeschen }
            if !bleibende.isEmpty {
                var jeArt: [OrdnerArt: Int] = [:]
                for verwendung in bleibende { jeArt[verwendung.art, default: 0] += 1 }
                let teile = jeArt
                    .sorted { plan.darstellung($0.key).rang < plan.darstellung($1.key).rang }
                    .map { OrdnerVorschauText.anzahlDativ($0.value, plan.darstellung($0.key)) }
                hinweise.append("Verwendet in \(OrdnerVorschauText.aufzaehlung(teile)); beim Löschen fällt der Verweis dort weg.")
            }
            let offen = zeile.inhalte.filter { entscheidungen[$0] != .inAppLoeschen }
            if !offen.isEmpty {
                hinweise.append(offen.count == 1
                    ? "Enthält 1 Objekt, das nicht zum Löschen entschieden ist."
                    : "Enthält \(offen.count) Objekte, die nicht zum Löschen entschieden sind.")
            }
        case .inAppGeloescht(let ordnerGeaendert):
            if ordnerGeaendert {
                hinweise.append("Im Ordner seit dem letzten Abgleich geändert — „Im Ordner entfernen“ legt auch diese Fassung in den Papierkorb-Ordner.")
            }
        default:
            break
        }
        return hinweise
    }

    /// Gültige Entscheidungen (nur solche, die die Zeile anbietet).
    private var gueltigeEntscheidungen: [OrdnerKennung: OrdnerEntscheidung] {
        entscheidungen.filter { kennung, entscheidung in moeglichJeKennung[kennung]?.contains(entscheidung) == true }
    }

    private func anzahlEntschieden(_ entscheidung: OrdnerEntscheidung) -> Int {
        entscheidungen.values.filter { $0 == entscheidung }.count
    }

    var anzahlEntscheidungen: Int { entscheidungen.count }

    /// Löschungen: in der App löschen und im Ordner entfernen.
    var anzahlLoeschungen: Int { anzahlEntschieden(.inAppLoeschen) + anzahlEntschieden(.imOrdnerEntfernen) }

    // MARK: - Bestätigung

    /// Vor dem Anwenden zu bestätigen: alles, was sich nicht rückgängig machen lässt.
    var brauchtBestaetigung: Bool { !bestaetigungsZeilen.isEmpty }

    static let bestaetigungsTitel = "Unwiderrufliches anwenden?"

    /// Klartext der Bestätigung, je Satz eine Zeile.
    var bestaetigungsZeilen: [String] {
        var zeilen: [String] = []
        let loeschen = entscheidungen.filter { $0.value == .inAppLoeschen }.keys.compactMap(zeile)
        if !loeschen.isEmpty {
            var arten: [OrdnerArt: Int] = [:]
            for zeile in loeschen { arten[zeile.art, default: 0] += 1 }
            let davon = arten
                .sorted { plan.darstellung($0.key).rang < plan.darstellung($1.key).rang }
                .map { OrdnerVorschauText.anzahl($0.value, plan.darstellung($0.key)) }
            zeilen.append("\(OrdnerVorschauText.anzahl(loeschen.count, ("Objekt wird", "Objekte werden"))) in der App gelöscht (davon \(OrdnerVorschauText.aufzaehlung(davon))). Löschen in der App lässt sich nicht rückgängig machen.")
        }
        let entfernen = anzahlEntschieden(.imOrdnerEntfernen)
        if entfernen > 0 {
            zeilen.append("\(OrdnerVorschauText.anzahl(entfernen, ("Objekt wird", "Objekte werden"))) im Ordner in den Papierkorb-Ordner \(papierkorb)/ verschoben.")
        }
        let ueberschrieben = anzahlEntschieden(.appBehalten)
        if ueberschrieben > 0 {
            zeilen.append("\(OrdnerVorschauText.anzahl(ueberschrieben, ("Fassung im Ordner wird", "Fassungen im Ordner werden"))) überschrieben; die alte Fassung wandert nach \(papierkorb)/.")
        }
        let ersetzt = anzahlEntschieden(.ordnerUebernehmen)
        if ersetzt > 0 {
            zeilen.append("\(OrdnerVorschauText.anzahl(ersetzt, ("Fassung in der App wird", "Fassungen in der App werden"))) durch die des Ordners ersetzt.")
        }
        if !loeschen.isEmpty, plan.loeschWarnung != nil {
            let fehlen = anzahl(.aussenGeloescht)
            zeilen.append("Achtung: Im Ordner \(fehlen == 1 ? "fehlt" : "fehlen") \(OrdnerVorschauText.anzahl(fehlen, ("Objekt", "Objekte"))) (Massenlösch-Warnung). Mit „Anwenden“ bestätigst du ausdrücklich, dass \(loeschen.count) davon in der App gelöscht \(loeschen.count == 1 ? "wird" : "werden").")
        }
        return zeilen
    }

    /// Die Bestätigung wurde erteilt: anwenden.
    func bestaetigeUndWendeAn() async {
        zeigtBestaetigung = false
        bestaetigungErteilt = true
        await wendeAn()
    }

    // MARK: - Auswahl

    func istAusgewaehlt(_ kennung: OrdnerKennung) -> Bool { auswahl.contains(kennung) }

    /// Setzt die Auswahl einer Zeile; nicht wählbare Zeilen bleiben unberührt.
    func setze(_ kennung: OrdnerKennung, ausgewaehlt: Bool) {
        guard !laeuft, zeile(kennung)?.istWaehlbar == true, let gruppe = gruppeJeKennung[kennung] else { return }
        if ausgewaehlt {
            if auswahl.insert(kennung).inserted { ausgewaehltJeGruppe[gruppe, default: 0] += 1 }
        } else if auswahl.remove(kennung) != nil {
            ausgewaehltJeGruppe[gruppe, default: 0] -= 1
        }
        sageVoraus()
    }

    func wechsle(_ kennung: OrdnerKennung) {
        setze(kennung, ausgewaehlt: !istAusgewaehlt(kennung))
    }

    func waehleAlle(_ gruppe: OrdnerVorschauGruppe) {
        guard !laeuft else { return }
        for zeile in zeilen(in: gruppe) where zeile.istWaehlbar { auswahl.insert(zeile.kennung) }
        zaehleAuswahl()
    }

    func waehleKeine(_ gruppe: OrdnerVorschauGruppe) {
        guard !laeuft else { return }
        for zeile in zeilen(in: gruppe) { auswahl.remove(zeile.kennung) }
        zaehleAuswahl()
    }

    func anzahlAusgewaehlt(in gruppe: OrdnerVorschauGruppe) -> Int { ausgewaehltJeGruppe[gruppe] ?? 0 }

    // MARK: - Schließen

    /// Getroffene Entscheidungen oder eine gegenüber dem Standard geänderte Auswahl:
    /// Dann schließt die Vorschau nicht durch Wischen, und „Abbrechen“ fragt nach.
    var hatAenderungen: Bool {
        // Die Auswahl enthält nur wählbare Zeilen; Standard ist „alle“.
        !entscheidungen.isEmpty || auswahl.count != anzahlWaehlbar
    }

    private var anzahlWaehlbar: Int {
        OrdnerVorschauGruppe.allCases.filter(\.istHerein).reduce(0) { $0 + anzahl($1) }
    }

    /// Die Vorschau darf nicht durch Herunterwischen geschlossen werden.
    var istSchliessenGesperrt: Bool { laeuft || hatAenderungen }

    static let verwerfenTitel = "Vorschau verwerfen?"

    /// Text der Rückfrage „Vorschau verwerfen?“.
    var verwerfenText: String {
        let n = entscheidungen.count
        let auswahlGeaendert = auswahl.count != anzahlWaehlbar
        let was = switch (n, auswahlGeaendert) {
        case (0, _): "Die geänderte Auswahl geht"
        case (1, false): "1 Entscheidung geht"
        case (_, false): "\(n) Entscheidungen gehen"
        case (_, true): "\(OrdnerVorschauText.anzahl(n, ("Entscheidung", "Entscheidungen"))) und die geänderte Auswahl gehen"
        }
        return "\(was) verloren; angewendet wird nichts."
    }

    // MARK: - Fußleiste

    var anzahlAusgewaehlt: Int { auswahl.count }

    /// Meldung bei `planVeraltet`; sie steht in der Fußleiste neben „Neu berechnen“.
    static let veraltetMeldung = OrdnerAbgleichFehler.planVeraltet.errorDescription ?? ""

    /// Fehler oben in der Liste. „Plan veraltet“ steht nur in der Fußleiste.
    var listenFehler: String? { istVeraltet ? nil : fehlermeldung }

    /// Was die Fußleiste über dem Knopf zeigt; bei `.veraltet` heißt der Knopf „Neu berechnen“.
    var fusszeile: OrdnerVorschauFusszeile {
        if let text = fortschrittText { return .fortschritt(text) }
        if istVeraltet { return .veraltet(fehlermeldung ?? Self.veraltetMeldung) }
        if let fehler = fehlermeldung { return .fehler(fehler) }
        return .erklaerung(anwendenErklaerung)
    }

    /// Zeilen, deren Fassung die App in den Ordner schreibt.
    var anzahlHinaus: Int { anzahl(.hinaus) + anzahl(.nichtUebernommen) }

    var anzahlUnberuehrt: Int { anzahl(.konflikte) + anzahl(.aussenGeloescht) + anzahl(.inAppGeloescht) }

    /// Konflikte und Löschungen ohne Entscheidung.
    var anzahlOffen: Int { anzahlUnberuehrt - anzahlEntscheidungen }

    /// Was angewendet wird: gewählte „herein“-Zeilen und Entscheidungen — ohne die, die
    /// nicht übernommen würden (R17).
    var anzahlAnzuwenden: Int { anzahlAusgewaehlt + anzahlEntscheidungen - anzahlNichtUebernommen }

    /// Gewählte bzw. entschiedene Zeilen, die nicht übernommen würden (R17).
    var anzahlNichtUebernommen: Int { nichtUebernommen.count }

    /// Gewählte „herein“-Zeilen, die tatsächlich eingelesen werden.
    private var anzahlEingelesen: Int { auswahl.count { nichtUebernommen[$0] == nil } }

    /// Gibt es nichts einzulesen oder zu entscheiden, aber etwas hinauszuschreiben,
    /// heißt der Knopf „Hinausschreiben“. Löschungen nennt er ausdrücklich.
    var anwendenTitel: String {
        if anzahlAnzuwenden == 0, anzahlHinaus > 0 { return "Hinausschreiben" }
        let loeschungen = anzahlLoeschungen
        if loeschungen > 0 {
            return "Anwenden (\(anzahlAnzuwenden) · \(OrdnerVorschauText.anzahl(loeschungen, ("Löschung", "Löschungen"))))"
        }
        return "Anwenden (\(anzahlAnzuwenden))"
    }

    var kannAnwenden: Bool {
        !laeuft && !istVeraltet && (anzahlAnzuwenden > 0 || anzahlHinaus > 0)
    }

    /// Was beim Anwenden geschieht, in Klartext.
    var anwendenErklaerung: String {
        var saetze: [String] = []
        let hinaus = anzahlHinaus
        if anzahlAnzuwenden == 0, hinaus == 0 {
            saetze.append("Es gibt nichts anzuwenden.")
        } else if anzahlEingelesen > 0 || hinaus > 0 {
            let ein = OrdnerVorschauText.anzahl(anzahlEingelesen, ("Objekt wird", "Objekte werden"))
            saetze.append("\(ein) eingelesen, \(hinaus) hinausgeschrieben.")
        }
        if anzahlNichtUebernommen > 0 {
            let n = anzahlNichtUebernommen
            saetze.append("\(OrdnerVorschauText.anzahl(n, ("Zeile wird", "Zeilen werden"))) nicht übernommen, weil sie an Gelöschtem oder nicht Übernommenem \(n == 1 ? "hängt" : "hängen") (an der Zeile vermerkt).")
        }
        let abgewaehlt = anzahlWaehlbar - anzahlAusgewaehlt
        if abgewaehlt > 0 {
            saetze.append("\(OrdnerVorschauText.anzahl(abgewaehlt, ("abgewählte Zeile bleibt", "abgewählte Zeilen bleiben"))) unverändert.")
        }
        if anzahlEntscheidungen > 0 {
            var satz = "\(OrdnerVorschauText.anzahl(anzahlEntscheidungen, ("Entscheidung", "Entscheidungen"))) zu Konflikten und Löschungen"
            if anzahlLoeschungen > 0 {
                satz += ", davon \(OrdnerVorschauText.anzahl(anzahlLoeschungen, ("Löschung", "Löschungen")))"
            }
            saetze.append(satz + ".")
        }
        if anzahlOffen > 0 {
            saetze.append("\(OrdnerVorschauText.anzahl(anzahlOffen, ("Konflikt bzw. Löschung", "Konflikte bzw. Löschungen"))) ohne Entscheidung \(anzahlOffen == 1 ? "bleibt" : "bleiben") unangetastet.")
        }
        if anzahl(.abgelehnt) > 0 {
            saetze.append("Abgelehntes wird weder eingelesen noch überschrieben.")
        }
        return saetze.joined(separator: " ")
    }

    var fortschrittAnteil: Double? { laeuft ? OrdnerVorschauText.anteil(fortschritt) : nil }

    var fortschrittText: String? {
        guard laeuft else { return nil }
        if let fortschritt { return OrdnerVorschauText.fortschritt(fortschritt) }
        return laufText
    }

    // MARK: - Anwenden

    /// Wendet Auswahl und Entscheidungen an. Ist Unwiderrufliches entschieden, wird
    /// erst die Bestätigung gezeigt; angewendet wird nach `bestaetigeUndWendeAn()`.
    /// Erfolg: `beendet` mit dem Ergebnis. `planVeraltet`: Zustand „neu berechnen“.
    /// Andere Fehler: Meldung, die Vorschau bleibt.
    func wendeAn() async {
        guard kannAnwenden else { return }
        if brauchtBestaetigung, !bestaetigungErteilt {
            zeigtBestaetigung = true
            return
        }
        let bestaetigt = bestaetigungErteilt
        bestaetigungErteilt = false
        let fuerLauf = OrdnerEntscheidungen(gueltigeEntscheidungen,
                                            massenLoeschungBestaetigt: bestaetigt && plan.loeschWarnung != nil)
        laeuft = true
        laufText = anzahlAnzuwenden > 0 ? "Wird angewendet …" : "Wird hinausgeschrieben …"
        fortschritt = nil
        fehlermeldung = nil
        defer {
            laeuft = false
            laufText = nil
            fortschritt = nil
        }
        // Anzeige zeichnen lassen, bevor das Abbild den MainActor belegt.
        try? await Task.sleep(for: .milliseconds(30))

        let uhr = ContinuousClock()
        let start = uhr.now
        do {
            let ergebnis = try await anbindung.wendeAn(plan: plan, auswahl: auswahl, entscheidungen: fuerLauf,
                                                       fortschritt: melder)
            beendet(ergebnis, uhr.now - start)
        } catch let fehler as OrdnerAbgleichFehler {
            if fehler == .planVeraltet {
                istVeraltet = true
                fehlermeldung = Self.veraltetMeldung
            } else {
                fehlermeldung = fehler.localizedDescription
            }
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    /// Rechnet den Plan neu (nach `planVeraltet`). Die bisherige Auswahl bleibt
    /// erhalten; neu hinzugekommene „herein“-Zeilen sind gewählt. Entscheidungen
    /// bleiben, soweit die Zeile sie weiter anbietet.
    func berechneNeu() async {
        guard !laeuft else { return }
        laeuft = true
        laufText = "Bestand wird gelesen …"
        fortschritt = nil
        fehlermeldung = nil
        defer {
            laeuft = false
            laufText = nil
            fortschritt = nil
        }
        try? await Task.sleep(for: .milliseconds(30))
        do {
            let neu = try await anbindung.plane(fortschritt: melder)
            let bisherWaehlbar = plan.standardAuswahl
            let bisherGewaehlt = auswahl
            plan = neu
            auswahl = neu.standardAuswahl.filter { !bisherWaehlbar.contains($0) || bisherGewaehlt.contains($0) }
            entscheidungen = OrdnerEntscheidungen(entscheidungen).gueltig(fuer: neu)
            ordne()
            if let detail = detailKennung, zeile(detail) == nil { detailKennung = nil }
            istVeraltet = false
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    private var melder: OrdnerFortschrittMelder {
        { [weak self] stand in
            Task { @MainActor in self?.uebernimm(stand) }
        }
    }

    /// Meldungen kommen als einzelne Tasks und können sich überholen oder nach dem
    /// Lauf eintreffen.
    private func uebernimm(_ stand: OrdnerFortschritt) {
        guard laeuft else { return }
        if let bisher = fortschritt, bisher.abschnitt == stand.abschnitt, bisher.gesamt == stand.gesamt,
           bisher.erledigt >= stand.erledigt { return }
        fortschritt = stand
    }
}
