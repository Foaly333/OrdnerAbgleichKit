//
//  OrdnerAbgleichErgebnisAbschnitte.swift
//  OrdnerAbgleichViewKit
//
//  Abschnitt „Letzter Lauf“ der Einstiegsansicht: Ergebnis von „In Ordner
//  schreiben“ bzw. eines angewendeten Abgleichs.
//

import SwiftUI
import OrdnerAbgleichCoreKit

/// Ergebnis von „In Ordner schreiben“.
struct OrdnerSchreibErgebnisAbschnitt: View {
    let ergebnis: OrdnerSchreibErgebnis
    let zeitText: String?
    var unangetastet: [(grund: OrdnerUnangetastetGrund, anzahl: Int)] = []

    var body: some View {
        Section {
            if let zeitText {
                LabeledContent("Zeitpunkt", value: zeitText)
                    .accessibilityIdentifier("ordnerAbgleich.zeitpunkt")
            }
            OrdnerPfadListe(titel: "Geschrieben", pfade: ergebnis.geschrieben, id: "ordnerAbgleich.geschrieben")
            LabeledContent("Unverändert") { Text("\(ergebnis.unveraendert)").monospacedDigit() }
                .accessibilityIdentifier("ordnerAbgleich.unveraendert")
            if !ergebnis.verschoben.isEmpty {
                OrdnerPfadListe(titel: "Verschoben", pfade: ergebnis.verschoben.map { "\($0.von) → \($0.nach)" },
                                id: "ordnerAbgleich.verschoben")
            }
            let papierkorb = (ergebnis.entfernt + ergebnis.imOrdnerEntfernt + ergebnis.gesichert).sorted()
            if !papierkorb.isEmpty {
                OrdnerPfadListe(titel: "In den Papierkorb verschoben", pfade: papierkorb, id: "ordnerAbgleich.papierkorb")
            }
            if !ergebnis.nichtGeschrieben.isEmpty {
                OrdnerPfadListe(titel: "Nicht geschrieben (außen geändert)", pfade: ergebnis.nichtGeschrieben,
                                id: "ordnerAbgleich.nichtGeschrieben")
            }
            OrdnerPfadListe(titel: "Überzählig", pfade: ergebnis.ueberzaehlig, id: "ordnerAbgleich.ueberzaehlig")
            if ergebnis.unangetastet > 0 {
                DisclosureGroup {
                    ForEach(unangetastet, id: \.grund) { eintrag in
                        LabeledContent(eintrag.grund.bezeichnung) { Text("\(eintrag.anzahl)").monospacedDigit() }
                            .font(.callout)
                    }
                    Text("Details unter „Abgleichen…“.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } label: {
                    LabeledContent("Unangetastet") { Text("\(ergebnis.unangetastet)").monospacedDigit() }
                }
                .accessibilityIdentifier("ordnerAbgleich.unangetastet")
            }
            OrdnerHinweisZeilen(hinweise: ergebnis.hinweise)
        } header: {
            Text("Letzter Lauf · In Ordner schreiben")
        }
    }
}

/// Ergebnis eines angewendeten Abgleichs.
struct OrdnerAnwendeErgebnisAbschnitt: View {
    let ergebnis: OrdnerAnwendeErgebnis
    let zeitText: String?
    let uebersprungen: [String]
    var papierkorb: [String] = []
    let offenGeblieben: String?
    let hinweise: [String]

    var body: some View {
        Section {
            if let zeitText {
                LabeledContent("Zeitpunkt", value: zeitText)
                    .accessibilityIdentifier("ordnerAbgleich.zeitpunkt")
            }
            zahl("Eingelesen neu", ergebnis.eingelesen.neu.count, id: "ordnerAbgleich.ergebnis.neu")
            zahl("Eingelesen geändert", ergebnis.eingelesen.geaendert.count, id: "ordnerAbgleich.ergebnis.geaendert")
            zahl("Eingelesen verschoben", ergebnis.eingelesen.verschoben.count, id: "ordnerAbgleich.ergebnis.verschoben")
            OrdnerPfadListe(titel: "Hinausgeschrieben", pfade: ergebnis.hinaus.geschrieben, id: "ordnerAbgleich.ergebnis.hinaus")
            if !ergebnis.hinaus.verschoben.isEmpty {
                OrdnerPfadListe(titel: "Im Ordner verschoben", pfade: ergebnis.hinaus.verschoben.map { "\($0.von) → \($0.nach)" },
                                id: "ordnerAbgleich.ergebnis.altVerschoben")
            }
            zahl("Gelöscht in der App", ergebnis.eingelesen.geloescht.count, id: "ordnerAbgleich.ergebnis.geloescht")
            OrdnerPfadListe(titel: "In den Papierkorb verschoben", pfade: papierkorb, id: "ordnerAbgleich.ergebnis.papierkorb")
            zahl("Konflikte entschieden", ergebnis.konflikteEntschieden, id: "ordnerAbgleich.ergebnis.konflikteEntschieden")
            zahl("Löschungen entschieden", ergebnis.loeschungenEntschieden, id: "ordnerAbgleich.ergebnis.loeschungenEntschieden")
            if !uebersprungen.isEmpty {
                OrdnerPfadListe(titel: "Übersprungen", pfade: uebersprungen, id: "ordnerAbgleich.ergebnis.uebersprungen",
                                schrift: .caption)
            }
            if !ergebnis.hinaus.nichtGeschrieben.isEmpty {
                OrdnerPfadListe(titel: "Nicht geschrieben (außen geändert)", pfade: ergebnis.hinaus.nichtGeschrieben,
                                id: "ordnerAbgleich.ergebnis.nichtGeschrieben")
            }
            if let offenGeblieben {
                Label {
                    Text(offenGeblieben).fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                }
                .accessibilityIdentifier("ordnerAbgleich.ergebnis.offen")
            }
            OrdnerHinweisZeilen(hinweise: hinweise)
        } header: {
            Text("Letzter Lauf · Abgleich")
        }
    }

    private func zahl(_ titel: String, _ wert: Int, id: String) -> some View {
        LabeledContent(titel) { Text("\(wert)").monospacedDigit() }
            .accessibilityIdentifier(id)
    }
}
