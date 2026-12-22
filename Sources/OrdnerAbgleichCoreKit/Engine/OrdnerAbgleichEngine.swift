//
//  OrdnerAbgleichEngine.swift
//  OrdnerAbgleichCoreKit
//
//  Die Engine: planen, anwenden, hinausschreiben — für eine App (Andockstelle) und
//  eine Ablage (Ordner oder Speicher).
//
//  - `plane`: Abbild bauen (MainActor), Ordner lesen, Stand laden, einordnen (abseits
//    des MainActors), Vorprüfung der App (MainActor). Ein leerer Ordner bei bekanntem
//    Stand ist ein Neubeginn; fehlt ein großer Teil, trägt der Plan die Massenlösch-Warnung.
//  - `wendeAn`: Plan neu rechnen und mit dem gezeigten vergleichen („Plan veraltet“),
//    gewählte Zeilen und Entscheidungen in einer Transaktion der App einlesen bzw.
//    löschen, Abbild neu bauen, hinausschreiben, Stand fortschreiben.
//  - `schreibe`: nur hinaus — auch das geht über den Plan: Außen Geändertes, das nicht
//    eingelesen ist, wird nie überschritten oder entfernt.
//

import Foundation

/// Abgleich eines App-Bestands mit einer Ablage.
public final class OrdnerAbgleichEngine<Domaene: OrdnerAbgleichDomaene> {

    /// Die Andockstelle der App.
    public let domaene: Domaene
    private let standStore: any OrdnerAbgleichStandStoreProtocol
    private let jetzt: () -> Date

    /// Empfängt die Dauer jeder Phase (Abbild, Lesen, Signaturen, Verweise, Einordnen,
    /// Vorprüfung, Einlesen, Hinausschreiben, Stand) — für Messroutinen. Phasen beim
    /// Anwenden tragen das Präfix `anwenden.` (neu rechnen) bzw. `nachher.` (nach dem
    /// Einlesen). Signposts schreibt die Engine auch ohne Melder.
    public var messung: OrdnerMessMelder?

    /// Melder mit Präfix vor jedem Phasennamen.
    private func messung(praefix: String) -> OrdnerMessMelder? {
        guard let messung else { return nil }
        return { messung(OrdnerMesswert(phase: praefix + $0.phase, dauer: $0.dauer)) }
    }

    /// - Parameters:
    ///   - domaene: die Andockstelle der App.
    ///   - standStore: Ablage der Stände; Standard `Application Support/OrdnerAbgleich`.
    ///   - jetzt: Uhr (Tests).
    public init(domaene: Domaene,
                standStore: any OrdnerAbgleichStandStoreProtocol = OrdnerAbgleichStandStore(),
                jetzt: @escaping () -> Date = { .now }) {
        self.domaene = domaene
        self.standStore = standStore
        self.jetzt = jetzt
    }

    private var konfiguration: OrdnerAbgleichKonfiguration { domaene.konfiguration }

    // MARK: - Stand

    /// Ob und von wann ein Abgleichsstand für die Ablage vorliegt.
    public func standStatus(fuer ablage: some OrdnerAblage) -> OrdnerStandStatus {
        switch standStore.lade(fuer: ablage.standSchluessel) {
        case .keiner: .keiner
        case .geladen(let stand): .geladen(zeitpunkt: stand.zeitpunkt)
        case .unbrauchbar(let grund): .unbrauchbar(grund: grund)
        }
    }

    /// Verwirft den Stand — „Neu beginnen…“ und „Ordner vergessen“. Die Datei wird
    /// beiseitegelegt, nicht gelöscht.
    /// - Returns: Name der beiseitegelegten Datei; `nil`, wenn kein Stand vorlag.
    @discardableResult
    public func verwirfStand(fuer ablage: some OrdnerAblage) throws -> String? {
        try standStore.legeBeiseite(fuer: ablage.standSchluessel, anlass: "verworfen", zeitpunkt: jetzt())
    }

    // MARK: - Planen

    /// Ordnet je Objekt ein, was ein Abgleich täte — ohne etwas zu schreiben.
    public func plane(in ablage: some OrdnerAblage, fortschritt: OrdnerFortschrittMelder? = nil) async throws -> OrdnerAbgleichPlan {
        try await rechne(ablage, fortschritt: fortschritt, messung: messung).plan
    }

    /// Abbild bauen (MainActor), Stand laden, Ordner lesen und einordnen (abseits des
    /// MainActors), Neubeginn erkennen, Hinweise sammeln.
    private func rechne(_ ablage: some OrdnerAblage, fortschritt: OrdnerFortschrittMelder?,
                        messung: OrdnerMessMelder?) async throws
        -> OrdnerRechnung<Domaene.Dokument> {
        fortschritt?(OrdnerFortschritt(abschnitt: .bestand))
        let abbild = try await OrdnerMessen.miss("abbild", messung) { try await baueAbbild() }
        fortschritt?(OrdnerFortschritt(abschnitt: .ordner))
        let geladen = OrdnerMessen.miss("standLaden", messung) { standStore.lade(fuer: ablage.standSchluessel) }
        var rechnung = try await Self.rechneNebenlaeufig(domaene: domaene, abbild: abbild, ablage: ablage, stand: geladen.stand,
                                                         messung: messung)
        let darstellung = domaene

        // Ein geleerter Ordner ist ein Neubeginn, keine Massenlöschung.
        var vorn: [String] = []
        if let alt = rechnung.stand,
           OrdnerNeubeginn.istNeubeginn(ordner: rechnung.ordner, stand: alt,
                                        istBestandsobjekt: { darstellung.darstellung($0).istBestandsobjekt }) {
            rechnung = try await Self.rechneNebenlaeufig(domaene: domaene, abbild: abbild,
                                                         ordnerDateien: rechnung.ordnerDateien, stand: nil,
                                                         messung: messung)
            rechnung.standVerworfen = alt.zeitpunkt
            vorn.append(OrdnerNeubeginn.hinweis(standVom: alt.zeitpunkt))
        }
        // Vorprüfung der App gegen ihren Bestand (R13) — auch beim Anwenden: Weicht sie
        // von der Vorschau ab, ist der Plan veraltet (R5).
        rechnung = await vorpruefe(rechnung, messung: messung)
        rechnung.plan.standVerworfen = rechnung.standVerworfen
        if let stand = rechnung.stand {
            let n = rechnung.plan.zeilen.count { if case .aussenGeloescht = $0.einordnung { true } else { false } }
            rechnung.plan.loeschWarnung = OrdnerNeubeginn.loeschWarnung(
                aussenGeloescht: n, bekannt: stand.objekte.count, mindestens: konfiguration.mindestLoeschungen)
        }
        switch geladen {
        case .keiner:
            rechnung.plan.stand = .keiner
        case .geladen(let stand):
            rechnung.plan.stand = rechnung.standVerworfen == nil ? .geladen(zeitpunkt: stand.zeitpunkt) : .keiner
        case .unbrauchbar(let grund):
            rechnung.plan.stand = .unbrauchbar(grund: grund)
            vorn.insert("\(grund) Verglichen wird ohne Stand.", at: 0)
        }
        rechnung.plan.hinweise = vorn + rechnung.plan.hinweise
        return rechnung
    }

    /// Fragt die App nach Ablehnungen gegen ihren Bestand und arbeitet sie in den Plan ein.
    private func vorpruefe(_ rechnung: OrdnerRechnung<Domaene.Dokument>,
                           messung: OrdnerMessMelder?) async -> OrdnerRechnung<Domaene.Dokument> {
        let kandidaten = OrdnerVorpruefung.kandidaten(rechnung)
        guard !kandidaten.einlesen.isEmpty || !kandidaten.loeschen.isEmpty else { return rechnung }
        let plan = rechnung.plan
        let einlesen = Self.geordnet(kandidaten.einlesen.compactMap {
            rechnung.ordner.objekte[$0] ?? rechnung.ordner.abgelehnteObjekte[$0]
        }, domaene: domaene)
            .compactMap { objekt in
                plan.zeile(objekt.kennung).map {
                    OrdnerEinleseZeile(zeile: $0, ordner: objekt, app: rechnung.app.objekte[objekt.kennung])
                }
            }
        let loeschen = Self.geordnet(kandidaten.loeschen.compactMap { rechnung.app.objekte[$0] }, domaene: domaene)
            .reversed()
            .compactMap { objekt in plan.zeile(objekt.kennung).map { OrdnerLoeschZeile(zeile: $0, app: objekt) } }
        let auftrag = OrdnerVorpruefAuftrag(einlesen: einlesen, loeschen: Array(loeschen),
                                            app: rechnung.app.objekte, ordner: rechnung.ordner.objekte)
        let gruende = await OrdnerMessen.miss("vorpruefung", messung) { await domaene.pruefeVorabMitFolgen(auftrag) }
        guard !gruende.isEmpty else { return rechnung }
        return await Self.wendeVorpruefungAn(gruende, auf: rechnung, domaene: domaene, messung: messung)
    }

    @concurrent
    private nonisolated static func wendeVorpruefungAn(_ gruende: [OrdnerKennung: OrdnerVorabGrund],
                                                       auf rechnung: OrdnerRechnung<Domaene.Dokument>,
                                                       domaene: Domaene,
                                                       messung: OrdnerMessMelder?) async -> OrdnerRechnung<Domaene.Dokument> {
        OrdnerMessen.miss("vorpruefung.einarbeiten", messung) { OrdnerVorpruefung.wende(gruende, auf: rechnung, domaene: domaene) }
    }

    /// Das Abbild der App samt Manifest.
    private func baueAbbild() async throws -> OrdnerAbbild {
        var abbild: OrdnerAbbild
        do {
            abbild = try await domaene.abbild()
        } catch let fehler as OrdnerAbgleichFehler {
            throw fehler
        } catch {
            throw OrdnerAbgleichFehler.abbildFehlgeschlagen(error.localizedDescription)
        }
        if let manifest = konfiguration.manifest {
            abbild.dateien[manifest] = OrdnerManifest.inhalt(konfiguration)
        }
        return abbild
    }

    @concurrent
    private nonisolated static func rechneNebenlaeufig(domaene: Domaene, abbild: OrdnerAbbild, ablage: some OrdnerAblage,
                                                       stand: OrdnerAbgleichStand?,
                                                       messung: OrdnerMessMelder?) async throws
        -> OrdnerRechnung<Domaene.Dokument> {
        let dateien = try OrdnerMessen.miss("ordnerLesen", messung) { try ablage.liesBestand(domaene.konfiguration.leseRegeln) }
        return try OrdnerRechner.rechne(domaene: domaene, abbild: abbild, ordnerDateien: dateien, stand: stand,
                                        messung: messung)
    }

    @concurrent
    private nonisolated static func rechneNebenlaeufig(domaene: Domaene, abbild: OrdnerAbbild,
                                                       ordnerDateien: [String: OrdnerDateiInhalt],
                                                       stand: OrdnerAbgleichStand?,
                                                       messung: OrdnerMessMelder?) async throws
        -> OrdnerRechnung<Domaene.Dokument> {
        try OrdnerRechner.rechne(domaene: domaene, abbild: abbild, ordnerDateien: ordnerDateien, stand: stand,
                                 messung: messung)
    }

    @concurrent
    private nonisolated static func liesNebenlaeufig(domaene: Domaene, abbild: OrdnerAbbild,
                                                     messung: OrdnerMessMelder?) async throws
        -> OrdnerLeseErgebnis<Domaene.Dokument> {
        try OrdnerLeser.lies(OrdnerManifest.ohne(abbild.dateien, domaene.konfiguration), seite: .app, domaene: domaene,
                             messung: messung)
    }

    // MARK: - Schreiben

    /// Schreibt den Bestand hinaus („In Ordner schreiben“). Unangetastet bleibt, was der
    /// Plan schützt: außen Geändertes, Konflikte, Löschungen, Abgelehntes.
    public func schreibe(in ablage: some OrdnerAblage, fortschritt: OrdnerFortschrittMelder? = nil) async throws
        -> OrdnerSchreibErgebnis {
        let rechnung = try await rechne(ablage, fortschritt: fortschritt, messung: messung)
        var ergebnis = try await schreibeHinaus(rechnung.abbild, gelesen: rechnung.app, rechnung: rechnung,
                                               eingelesen: OrdnerEinleseErgebnis(), ablage: ablage,
                                               fortschritt: fortschritt, messung: messung)
        ergebnis.hinweise = Self.vorhinweise(rechnung) + ergebnis.hinweise
        return ergebnis
    }

    /// Hinweise vorn im Ergebnis: Massenlösch-Warnung, Neubeginn, unbrauchbarer Stand.
    private static func vorhinweise(_ rechnung: OrdnerRechnung<Domaene.Dokument>) -> [String] {
        [rechnung.plan.loeschWarnung].compactMap { $0 } + rechnung.plan.hinweise
    }

    /// Schreibt hinaus, was der Plan nicht schützt, entfernt alte Pfade und schreibt
    /// den Stand fort. `abbild`/`gelesen`: der Bestand **nach** dem Einlesen.
    private func schreibeHinaus(_ abbild: OrdnerAbbild, gelesen: OrdnerLeseErgebnis<Domaene.Dokument>,
                                rechnung: OrdnerRechnung<Domaene.Dokument>, eingelesen: OrdnerEinleseErgebnis,
                                entscheide: OrdnerHinausEntscheide = .keine, ablage: some OrdnerAblage,
                                fortschritt: OrdnerFortschrittMelder?,
                                messung: OrdnerMessMelder?) async throws -> OrdnerSchreibErgebnis {
        let darstellung = domaene
        var auftrag = OrdnerMessen.miss("hinausPlanen", messung) {
            OrdnerHinausPlaner.plane(abbild: abbild, neu: gelesen, rechnung: rechnung, eingelesen: eingelesen,
                                     entscheide: entscheide,
                                     bezeichnung: { darstellung.darstellung($0).bezeichnung })
        }
        auftrag.papierkorb = konfiguration.papierkorbLauf(jetzt())
        auftrag.appVerwalteteOrdner = konfiguration.appVerwalteteOrdner
        var ergebnis = try await OrdnerMessen.miss("schreiben", messung) {
            try await Self.fuehreAusNebenlaeufig(auftrag, ablage: ablage, regeln: konfiguration.leseRegeln,
                                                 fortschritt: fortschritt)
        }
        // Nicht Geschriebenes blockiert sein Objekt: Es behält seinen Stand-Eintrag.
        if !ergebnis.nichtGeschrieben.isEmpty {
            let offen = Set(ergebnis.nichtGeschrieben.map(OrdnerNamen.vergleichsschluessel))
            for kennung in auftrag.vollstaendig
            where (auftrag.objektPfade[kennung] ?? []).contains(where: { offen.contains(OrdnerNamen.vergleichsschluessel($0)) }) {
                auftrag.vollstaendig.remove(kennung)
                auftrag.blockiert.insert(kennung)
            }
        }
        ergebnis.unangetastet = auftrag.geschuetzt.count
        ergebnis.unangetastetNachGrund = Self.unangetastetNachGrund(auftrag.geschuetzt, plan: rechnung.plan)
        let standHinweise = try await OrdnerMessen.miss("stand", messung) {
            try await schreibeStandFort(auftrag, neu: gelesen, rechnung: rechnung, ablage: ablage)
        }
        ergebnis.hinweise = Self.hinausHinweise(rechnung.plan, auftrag: auftrag, ergebnis: ergebnis,
                                                bezeichnung: { darstellung.darstellung($0).bezeichnung })
            + auftrag.hinweise + ergebnis.hinweise + standHinweise
        return ergebnis
    }

    @concurrent
    private nonisolated static func fuehreAusNebenlaeufig(_ auftrag: OrdnerHinausAuftrag, ablage: some OrdnerAblage,
                                                          regeln: OrdnerLeseRegeln,
                                                          fortschritt: OrdnerFortschrittMelder?) async throws
        -> OrdnerSchreibErgebnis {
        try OrdnerSchreiber.fuehreAus(auftrag, in: ablage, regeln: regeln, fortschritt: fortschritt)
    }

    /// Zählt die unangetasteten Zeilen je Einordnung.
    static func unangetastetNachGrund(_ geschuetzt: Set<OrdnerKennung>,
                                      plan: OrdnerAbgleichPlan) -> [OrdnerUnangetastetGrund: Int] {
        var zaehler: [OrdnerUnangetastetGrund: Int] = [:]
        for zeile in plan.zeilen where geschuetzt.contains(zeile.kennung) {
            if let grund = OrdnerUnangetastetGrund(zeile.einordnung) { zaehler[grund, default: 0] += 1 }
        }
        return zaehler
    }

    /// Macht sichtbar, wenn Zeilen „hinaus“ nichts bewirkt haben.
    static func hinausHinweise(_ plan: OrdnerAbgleichPlan, auftrag: OrdnerHinausAuftrag, ergebnis: OrdnerSchreibErgebnis,
                               bezeichnung: (OrdnerArt) -> String) -> [String] {
        let hinaus = plan.zeilen.filter {
            switch $0.einordnung {
            case .hinaus, .nichtUebernommen: true
            default: false
            }
        }
        guard !hinaus.isEmpty else { return [] }
        var hinweise: [String] = []
        let blockiert = hinaus.filter { auftrag.blockiert.contains($0.kennung) }
        if !blockiert.isEmpty {
            let namen = blockiert.prefix(3).map { "\(bezeichnung($0.art)) „\($0.titel)“" }.joined(separator: ", ")
            let rest = blockiert.count > 3 ? " und \(blockiert.count - 3) weitere" : ""
            hinweise.append("\(blockiert.count) von \(OrdnerZahlwort.anzahl(hinaus.count, "Objekt", "Objekten")) zum Hinausschreiben \(blockiert.count == 1 ? "wurde" : "wurden") nicht vollständig geschrieben: \(namen)\(rest).")
        }
        if ergebnis.geschrieben.isEmpty, ergebnis.verschoben.isEmpty, ergebnis.entfernt.isEmpty {
            hinweise.append("Die Vorschau nannte \(OrdnerZahlwort.anzahl(hinaus.count, "Objekt", "Objekte")) zum Hinausschreiben, im Ordner hat sich aber keine Datei geändert.")
        }
        return hinweise
    }

    /// Hinweis, wenn der Stand wegen eines leeren Ordners verworfen wurde.
    public nonisolated static var standBeiseiteHinweis: String {
        "Der bisherige Abgleichsstand wurde beiseitegelegt und wird nicht mehr verwendet; der Ordner gilt ab jetzt mit dem eben geschriebenen Stand als abgeglichen."
    }

    /// Hinweis, wenn der bisherige Stand unbrauchbar war.
    public nonisolated static var standUnbrauchbarHinweis: String {
        "Der bisherige Abgleichsstand war unbrauchbar; er wurde beiseitegelegt und wird nicht mehr verwendet."
    }

    /// Stand nach dem Hinausschreiben: Was jetzt beidseitig gleich ist, bekommt den
    /// Eintrag des neuen Abbilds; Unangetastetes und nicht vollständig Geschriebenes
    /// behält seinen bisherigen. Scheitert das Speichern, ist es ein Hinweis — die
    /// Dateien sind geschrieben.
    private func schreibeStandFort(_ auftrag: OrdnerHinausAuftrag, neu: OrdnerLeseErgebnis<Domaene.Dokument>,
                                   rechnung: OrdnerRechnung<Domaene.Dokument>,
                                   ablage: some OrdnerAblage) async throws -> [String] {
        var objekte: [String: OrdnerStandEintrag] = [:]
        if let alt = rechnung.stand {
            for kennung in auftrag.geschuetzt.union(auftrag.blockiert) {
                if let eintrag = alt[kennung] { objekte[kennung.text] = eintrag }
            }
        }
        for kennung in auftrag.vollstaendig {
            if let objekt = neu.objekte[kennung] { objekte[kennung.text] = OrdnerStandEintrag(objekt) }
        }
        let stand = OrdnerAbgleichStand(ordner: ablage.standSchluessel, zeitpunkt: jetzt(), objekte: objekte)
        let verworfen = rechnung.standVerworfen != nil
        let ergebnis = await Self.speichereNebenlaeufig(stand, store: standStore, schluessel: ablage.standSchluessel,
                                                        verworfen: verworfen, zeitpunkt: jetzt())
        var hinweise = ergebnis
        if !neu.abgelehnt.isEmpty {
            hinweise.append("\(OrdnerZahlwort.anzahl(neu.abgelehnt.count, "Objekt", "Objekte")) der App \(neu.abgelehnt.count == 1 ? "fehlt" : "fehlen") im Abgleichsstand: "
                + neu.abgelehnt.prefix(3).map { "\($0.pfad) (\($0.grund))" }.joined(separator: "; "))
        }
        return hinweise
    }

    @concurrent
    private nonisolated static func speichereNebenlaeufig(_ stand: OrdnerAbgleichStand,
                                                          store: any OrdnerAbgleichStandStoreProtocol,
                                                          schluessel: String, verworfen: Bool,
                                                          zeitpunkt: Date) async -> [String] {
        var hinweise: [String] = []
        do {
            if verworfen, try store.legeBeiseite(fuer: schluessel, anlass: "leerer-ordner", zeitpunkt: zeitpunkt) != nil {
                hinweise.append(standBeiseiteHinweis)
            }
            if try store.speichere(stand, fuer: schluessel) != nil {
                hinweise.append(standUnbrauchbarHinweis)
            }
        } catch {
            return ["Der Abgleichsstand konnte nicht gespeichert werden: \(error.localizedDescription)"]
        }
        return hinweise
    }

    // MARK: - Anwenden

    /// Wendet einen gezeigten Plan an.
    /// - Parameters:
    ///   - plan: der Plan, den die Vorschau gezeigt hat. Weicht der neu gerechnete ab —
    ///     auch, weil die Vorprüfung der App (`pruefeVorab`) jetzt anders urteilt —,
    ///     bricht der Lauf mit `OrdnerAbgleichFehler.planVeraltet` ab; angewendet wird
    ///     nur, was gezeigt wurde.
    ///   - auswahl: die anzuwendenden „herein“-Zeilen; andere Kennungen zählen nicht.
    ///   - entscheidungen: Konflikte und Löschungen; ohne Entscheidung bleibt eine Zeile
    ///     unberührt.
    public func wendeAn(plan gezeigt: OrdnerAbgleichPlan, auswahl: Set<OrdnerKennung>,
                        entscheidungen: OrdnerEntscheidungen = .keine, in ablage: some OrdnerAblage,
                        fortschritt: OrdnerFortschrittMelder? = nil) async throws -> OrdnerAnwendeErgebnis {
        let rechnung = try await rechne(ablage, fortschritt: fortschritt, messung: messung(praefix: "anwenden."))
        guard rechnung.plan.zeilen == gezeigt.zeilen else { throw OrdnerAbgleichFehler.planVeraltet }
        let plan = rechnung.plan
        let wahl = auswahl.filter { plan.zeile($0)?.istWaehlbar == true }

        let entschieden = entscheidungen.gueltig(fuer: plan)
        let zuLoeschen = entscheidungen.kennungen(.inAppLoeschen, in: plan)
        // Bei der Massenlösch-Warnung nie ohne ausdrückliche Bestätigung löschen.
        if plan.loeschWarnung != nil, !zuLoeschen.isEmpty, !entscheidungen.massenLoeschungBestaetigt {
            throw OrdnerAbgleichFehler.loeschungNichtBestaetigt(anzahl: zuLoeschen.count)
        }
        let einzulesen = wahl
            .union(entscheidungen.kennungen(.ordnerUebernehmen, in: plan))
            .union(entscheidungen.kennungen(.wiederEinlesen, in: plan))

        var ergebnis = OrdnerAnwendeErgebnis()
        for zeile in plan.zeilen {
            let hatEntscheidung = entschieden[zeile.kennung] != nil
            switch zeile.einordnung {
            case .konflikt:
                if hatEntscheidung { ergebnis.konflikteEntschieden += 1 } else { ergebnis.offeneKonflikte += 1 }
            case .aussenGeloescht, .inAppGeloescht:
                if hatEntscheidung { ergebnis.loeschungenEntschieden += 1 } else { ergebnis.offeneLoeschungen += 1 }
            case .abgelehnt: ergebnis.abgelehnt += 1
            case .herein where !wahl.contains(zeile.kennung): ergebnis.nichtAusgewaehlt += 1
            default: break
            }
        }

        // 1. Einlesen und Löschen in einer Transaktion der App.
        if !einzulesen.isEmpty || !zuLoeschen.isEmpty {
            fortschritt?(OrdnerFortschritt(abschnitt: .einlesen))
            ergebnis.eingelesen = try await OrdnerMessen.miss("einlesen", messung) {
                try await liesEin(einzulesen, loeschen: zuLoeschen, rechnung: rechnung)
            }
        }

        // 2. Abbild neu bauen, hinausschreiben, Stand fortschreiben.
        let nachher = messung(praefix: "nachher.")
        let neuesAbbild = try await OrdnerMessen.miss("abbild", nachher) { try await baueAbbild() }
        let gelesen = try await Self.liesNebenlaeufig(domaene: domaene, abbild: neuesAbbild, messung: nachher)
        let entscheide = OrdnerHinausEntscheide(
            hinausErzwungen: entscheidungen.kennungen(.appBehalten, in: plan)
                .union(entscheidungen.kennungen(.wiederHinausschreiben, in: plan)),
            imOrdnerEntfernen: entscheidungen.kennungen(.imOrdnerEntfernen, in: plan),
            inAppGeloescht: Set(ergebnis.eingelesen.geloescht)
        )
        ergebnis.hinaus = try await schreibeHinaus(neuesAbbild, gelesen: gelesen, rechnung: rechnung,
                                                   eingelesen: ergebnis.eingelesen, entscheide: entscheide,
                                                   ablage: ablage, fortschritt: fortschritt, messung: nachher)
        ergebnis.hinweise = Self.vorhinweise(rechnung) + ergebnis.eingelesen.hinweise
        if let korb = ergebnis.hinaus.papierkorb {
            ergebnis.hinweise.append("\(OrdnerZahlwort.anzahl(ergebnis.inPapierkorb, "Datei liegt", "Dateien liegen")) jetzt im Papierkorb-Ordner „\(korb)“ des Abgleichsordners.")
        }
        return ergebnis
    }

    /// Vorprüfung auf der Menge „App + gewählte Objekte“, dann ein Aufruf der App.
    private func liesEin(_ einzulesen: Set<OrdnerKennung>, loeschen zuLoeschen: Set<OrdnerKennung>,
                         rechnung: OrdnerRechnung<Domaene.Dokument>) async throws -> OrdnerEinleseErgebnis {
        let plan = rechnung.plan
        var ergebnis = OrdnerEinleseErgebnis()
        func ueberspringe(_ kennung: OrdnerKennung, _ grund: String) {
            let zeile = plan.zeile(kennung)
            ergebnis.uebersprungen.append(OrdnerUebersprungen(kennung: kennung, art: zeile?.art ?? .datei,
                                                              titel: zeile?.titel ?? kennung.text, grund: grund))
        }

        // Was die Vorschau bei dieser Wahl als „wird nicht übernommen“ zeigt (R17), wird
        // übersprungen — mit demselben Grund. Ein Objekt, das auf ein nicht gewähltes neues
        // Objekt verweist, in einem solchen liegt oder hart auf ein im selben Lauf
        // gelöschtes zeigt, steht dort.
        let vorhersage = plan.nichtUebernommen(einzulesen: einzulesen, geloescht: zuLoeschen)
        for (kennung, eintrag) in vorhersage.sorted(by: { $0.key < $1.key }) { ueberspringe(kennung, eintrag.grund) }
        var gewaehlt = OrdnerLeseErgebnis<Domaene.Dokument>()
        var nichtGewaehlt: [OrdnerKennung: OrdnerObjekt<Domaene.Dokument>] = [:]
        for (kennung, objekt) in rechnung.ordner.objekte {
            if einzulesen.contains(kennung), vorhersage[kennung] == nil {
                gewaehlt.objekte[kennung] = objekt
            } else if rechnung.app.objekte[kennung] == nil {
                nichtGewaehlt[kennung] = objekt
            }
        }
        // In der App verbleibende Objekte sind bekannt, zu löschende nicht.
        var app = rechnung.app
        for kennung in zuLoeschen { app.objekte.removeValue(forKey: kennung) }
        let geprueft = OrdnerVerweisPruefung.pruefe(gewaehlt, gegen: app, domaene: domaene, nichtGewaehlt: nichtGewaehlt)
        // Nichts wird still übersprungen (R17): Lehnt die Prüfung hier noch etwas ab, das
        // die Vorschau als „wird übernommen“ zeigte, wird nichts angewendet.
        if geprueft.abgelehnt.contains(where: { $0.kennung != nil }) { throw OrdnerAbgleichFehler.planVeraltet }

        let einleseZeilen = Self.geordnet(Array(geprueft.objekte.values), domaene: domaene).compactMap { objekt in
            plan.zeile(objekt.kennung).map {
                OrdnerEinleseZeile(zeile: $0, ordner: objekt, app: rechnung.app.objekte[objekt.kennung])
            }
        }
        let loeschZeilen = Self.geordnet(zuLoeschen.compactMap { rechnung.app.objekte[$0] }, domaene: domaene)
            .reversed()
            .compactMap { objekt in plan.zeile(objekt.kennung).map { OrdnerLoeschZeile(zeile: $0, app: objekt) } }
        guard !einleseZeilen.isEmpty || !loeschZeilen.isEmpty else { return ergebnis }

        let bericht: OrdnerEinleseBericht
        do {
            bericht = try await domaene.wendeAn(OrdnerEinleseAuftrag(einlesen: einleseZeilen, loeschen: Array(loeschZeilen),
                                                                     app: rechnung.app.objekte))
        } catch let fehler as OrdnerAbgleichFehler {
            throw fehler
        } catch {
            throw OrdnerAbgleichFehler.einlesenFehlgeschlagen(error.localizedDescription)
        }

        ergebnis.vergebeneKennungen = bericht.vergebeneKennungen
        ergebnis.hinweise = bericht.hinweise
        for (kennung, grund) in bericht.uebersprungen.sorted(by: { $0.key < $1.key }) { ueberspringe(kennung, grund) }
        // Was die App erst hier überspringt, hätte ihre Vorprüfung (R13) melden sollen; das
        // Ergebnis sagt es ausdrücklich (R17).
        let unangekuendigt = einleseZeilen.filter { bericht.uebersprungen[$0.zeile.kennung] != nil }
        if !unangekuendigt.isEmpty {
            let namen = unangekuendigt.prefix(3).map { "\(domaene.darstellung($0.zeile.art).bezeichnung) „\($0.zeile.titel)“" }
            let rest = unangekuendigt.count > 3 ? " und \(unangekuendigt.count - 3) weitere" : ""
            ergebnis.hinweise.append("\(OrdnerZahlwort.anzahl(unangekuendigt.count, "Objekt", "Objekte")) aus der Vorschau \(unangekuendigt.count == 1 ? "wurde" : "wurden") beim Einlesen übersprungen: \(namen.joined(separator: ", "))\(rest). Die Gründe stehen unter „Übersprungen“.")
        }
        for zeile in einleseZeilen where bericht.uebersprungen[zeile.zeile.kennung] == nil {
            let kennung = zeile.zeile.kennung
            ergebnis.angewendet.insert(kennung)
            let inApp = ergebnis.kennungInApp(kennung)
            switch zeile.zeile.einordnung {
            case .herein(.neu): ergebnis.neu.append(inApp)
            case .herein(.geaendert): ergebnis.geaendert.append(inApp)
            case .herein(.verschoben), .herein(.verschobenUndGeaendert): ergebnis.verschoben.append(inApp)
            case .konflikt: ergebnis.geaendert.append(inApp)
            case .inAppGeloescht: ergebnis.neu.append(inApp)
            default: break
            }
        }
        ergebnis.geloescht = loeschZeilen.map(\.zeile.kennung).filter { bericht.geloescht.contains($0) }
        return ergebnis
    }

    /// Elternobjekte vor ihren Kindern, sonst nach Rang der Art, Pfad, Kennung.
    static func geordnet(_ objekte: [OrdnerObjekt<Domaene.Dokument>], domaene: Domaene) -> [OrdnerObjekt<Domaene.Dokument>] {
        let nachKennung = Dictionary(objekte.map { ($0.kennung, $0) }, uniquingKeysWith: { a, _ in a })
        func tiefe(_ objekt: OrdnerObjekt<Domaene.Dokument>) -> Int {
            var tiefe = 0
            var besucht = Set<OrdnerKennung>()
            var aktuell = objekt.eltern
            while let eltern = aktuell, let objekt = nachKennung[eltern], besucht.insert(eltern).inserted {
                tiefe += 1
                aktuell = objekt.eltern
            }
            return tiefe
        }
        let tiefen = Dictionary(objekte.map { ($0.kennung, tiefe($0)) }, uniquingKeysWith: { a, _ in a })
        return objekte.sorted {
            let t0 = tiefen[$0.kennung] ?? 0, t1 = tiefen[$1.kennung] ?? 0
            if t0 != t1 { return t0 < t1 }
            let r0 = domaene.darstellung($0.art).rang, r1 = domaene.darstellung($1.art).rang
            if r0 != r1 { return r0 < r1 }
            if $0.pfad != $1.pfad { return $0.pfad < $1.pfad }
            return $0.kennung < $1.kennung
        }
    }
}
