//
//  OrdnerVorpruefung.swift
//  OrdnerAbgleichCoreKit
//
//  Vorprüfung der App gegen ihren Bestand beim Planen (Referenz R13,
//  `OrdnerAbgleichDomaene.pruefeVorab`): Kandidaten sammeln, Ablehnungen in den Plan
//  einarbeiten — `herein` wird abgelehnt (mit Folgewirkung wie R9), bei Konflikt und
//  Löschung wird die bestandsändernde Entscheidung gesperrt. Schon vom Kit abgelehnte
//  Objekte prüft die App mit, damit alle eigenständigen Gründe zugleich sichtbar sind (R14).
//

import Foundation

nonisolated enum OrdnerVorpruefung {

    /// Kennungen der Zeilen, die die Vorprüfung betrifft: was eingelesen bzw. gelöscht
    /// werden könnte, dazu vom Kit abgelehnte Objekte des Ordners (lesbar, aber an
    /// Verweisen, Art oder Ring gescheitert).
    static func kandidaten<D>(_ rechnung: OrdnerRechnung<D>) -> (einlesen: [OrdnerKennung], loeschen: [OrdnerKennung]) {
        let plan = rechnung.plan
        var einlesen: [OrdnerKennung] = []
        var loeschen: [OrdnerKennung] = []
        for zeile in plan.zeilen {
            switch zeile.einordnung {
            case .herein, .konflikt, .inAppGeloescht:
                if rechnung.ordner.objekte[zeile.kennung] != nil { einlesen.append(zeile.kennung) }
            case .abgelehnt where rechnung.ordner.abgelehnteObjekte[zeile.kennung] != nil:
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
    static func wende<D: OrdnerAbgleichDomaene>(_ gruende: [OrdnerKennung: OrdnerVorabGrund],
                                                auf rechnung: OrdnerRechnung<D.Dokument>,
                                                domaene: D) -> OrdnerRechnung<D.Dokument> {
        var ergebnis = rechnung
        var herein: [OrdnerKennung: OrdnerVorabGrund] = [:]
        var zusatz: [OrdnerKennung: OrdnerVorabGrund] = [:]
        var sperren: [OrdnerKennung: String] = [:]
        for zeile in rechnung.plan.zeilen {
            guard let roh = gruende[zeile.kennung] else { continue }
            let grund = text(roh.grund)
            switch zeile.einordnung {
            case .herein: herein[zeile.kennung] = OrdnerVorabGrund(grund, folgeVon: roh.folgeVon)
            case .konflikt, .inAppGeloescht: sperren[zeile.kennung] = grund
            case .aussenGeloescht where rechnung.plan.darstellung(zeile.art).istBestandsobjekt:
                sperren[zeile.kennung] = grund
            case .abgelehnt where rechnung.ordner.abgelehnteObjekte[zeile.kennung] != nil:
                zusatz[zeile.kennung] = OrdnerVorabGrund(grund, folgeVon: roh.folgeVon)
            default: break
            }
        }
        guard !herein.isEmpty || !sperren.isEmpty || !zusatz.isEmpty else { return rechnung }

        if !herein.isEmpty || !zusatz.isEmpty {
            var ordner = rechnung.ordner
            // Weiterer Grund an einer schon abgelehnten Zeile: anhängen. Ein eigener Grund
            // macht eine Folge-Ablehnung ursächlich; ein weiterer Folge-Grund ergänzt nur
            // die Ursachen.
            var ergaenzt = Set<OrdnerKennung>()
            for index in ordner.abgelehnt.indices {
                guard let kennung = ordner.abgelehnt[index].kennung, let grund = zusatz[kennung],
                      ergaenzt.insert(kennung).inserted else { continue }
                ordner.abgelehnt[index].grund += " " + grund.grund
                if grund.folgeVon.isEmpty {
                    ordner.abgelehnt[index].folgeVon = []
                } else if !ordner.abgelehnt[index].folgeVon.isEmpty {
                    ordner.abgelehnt[index].folgeVon = Array(Set(ordner.abgelehnt[index].folgeVon).union(grund.folgeVon)).sorted()
                }
            }
            if !herein.isEmpty {
                // Wie eine Ablehnung des Kits: aus dem Ordner nach `abgelehnt`, Fixpunkt über
                // Lage und Verweise.
                ordner = OrdnerVerweisPruefung.pruefe(ordner, gegen: rechnung.app, domaene: domaene, vorab: herein)
                OrdnerUnveraendertPruefung.trenne(&ordner, app: rechnung.app, stand: rechnung.stand,
                                                  ordnerDateien: rechnung.ordnerDateien)
            }
            ergebnis.ordner = ordner
            let zeilen = OrdnerEinordner.ordne(app: rechnung.app, ordner: ordner, stand: rechnung.stand, domaene: domaene)
            var arten: [OrdnerArt: OrdnerArtDarstellung] = [:]
            for art in Set(zeilen.map(\.art)) { arten[art] = rechnung.plan.arten[art] ?? domaene.darstellung(art) }
            ergebnis.plan.zeilen = zeilen
            ergebnis.plan.arten = arten
            ergebnis.plan.nichtZugeordnet = OrdnerRechner.nichtZugeordnet(ordner, app: rechnung.app)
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
