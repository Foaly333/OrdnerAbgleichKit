//
//  OrdnerVorpruefung.swift
//  OrdnerAbgleichCoreKit
//
//  Vorprüfung der App gegen ihren Bestand beim Planen (Referenz R13,
//  `OrdnerAbgleichDomaene.pruefeVorab`): Kandidaten sammeln, Ablehnungen in den Plan
//  einarbeiten — `herein` wird abgelehnt (mit Folgewirkung wie R9), bei Konflikt und
//  Löschung wird die bestandsändernde Entscheidung gesperrt.
//

import Foundation

nonisolated enum OrdnerVorpruefung {

    /// Kennungen der Zeilen, die die Vorprüfung betrifft: was eingelesen bzw. gelöscht
    /// werden könnte.
    static func kandidaten(_ plan: OrdnerAbgleichPlan) -> (einlesen: [OrdnerKennung], loeschen: [OrdnerKennung]) {
        var einlesen: [OrdnerKennung] = []
        var loeschen: [OrdnerKennung] = []
        for zeile in plan.zeilen {
            switch zeile.einordnung {
            case .herein, .konflikt, .inAppGeloescht:
                einlesen.append(zeile.kennung)
            case .aussenGeloescht where plan.darstellung(zeile.art).istBestandsobjekt:
                loeschen.append(zeile.kennung)
            default:
                break
            }
        }
        return (einlesen, loeschen)
    }

    /// Arbeitet die Ablehnungen der App in die Rechnung ein. Kennungen ohne passende
    /// Zeile werden übergangen.
    static func wende<D: OrdnerAbgleichDomaene>(_ gruende: [OrdnerKennung: String],
                                                auf rechnung: OrdnerRechnung<D.Dokument>,
                                                domaene: D) -> OrdnerRechnung<D.Dokument> {
        var ergebnis = rechnung
        var herein: [OrdnerKennung: String] = [:]
        var sperren: [OrdnerKennung: String] = [:]
        for zeile in rechnung.plan.zeilen {
            guard let roh = gruende[zeile.kennung] else { continue }
            let grund = text(roh)
            switch zeile.einordnung {
            case .herein: herein[zeile.kennung] = grund
            case .konflikt, .inAppGeloescht: sperren[zeile.kennung] = grund
            case .aussenGeloescht where rechnung.plan.darstellung(zeile.art).istBestandsobjekt:
                sperren[zeile.kennung] = grund
            default: break
            }
        }
        guard !herein.isEmpty || !sperren.isEmpty else { return rechnung }

        if !herein.isEmpty {
            // Wie eine Ablehnung des Kits: aus dem Ordner nach `abgelehnt`, Fixpunkt über
            // Lage und Verweise, dann neu einordnen.
            ergebnis.ordner = OrdnerVerweisPruefung.pruefe(rechnung.ordner, gegen: rechnung.app, domaene: domaene,
                                                          vorab: herein)
            let zeilen = OrdnerEinordner.ordne(app: rechnung.app, ordner: ergebnis.ordner, stand: rechnung.stand,
                                               domaene: domaene)
            var arten: [OrdnerArt: OrdnerArtDarstellung] = [:]
            for art in Set(zeilen.map(\.art)) { arten[art] = rechnung.plan.arten[art] ?? domaene.darstellung(art) }
            ergebnis.plan.zeilen = zeilen
            ergebnis.plan.arten = arten
        }
        for i in ergebnis.plan.zeilen.indices {
            guard let grund = sperren[ergebnis.plan.zeilen[i].kennung] else { continue }
            switch ergebnis.plan.zeilen[i].einordnung {
            case .konflikt, .inAppGeloescht, .aussenGeloescht: ergebnis.plan.zeilen[i].sperrGrund = grund
            default: break
            }
        }
        return ergebnis
    }

    private static func text(_ grund: String) -> String {
        let bereinigt = grund.trimmingCharacters(in: .whitespacesAndNewlines)
        return bereinigt.isEmpty ? "Von der App abgelehnt." : bereinigt
    }
}
