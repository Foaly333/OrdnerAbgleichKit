//
//  OrdnerAbgleichDetailAnsicht.swift
//  OrdnerAbgleichViewKit
//
//  Detail einer Zeile der Vorschau: Entscheidung, vollständige Pfade, Hinweise,
//  Grund einer Ablehnung, Differenz mit Feldern alt → neu, Listen und Texten mit
//  beiden Fassungen (zeilenweiser Vergleich).
//

import SwiftUI
import OrdnerAbgleichCoreKit

struct OrdnerAbgleichDetailAnsicht: View {
    let viewModel: OrdnerAbgleichVorschauViewModel
    let zeile: OrdnerPlanZeile

    var body: some View {
        let darstellung = viewModel.darstellung(zeile)
        List {
            Section {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: darstellung.symbol)
                        .font(.title2)
                        .foregroundStyle(viewModel.ton(zeile).farbe)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(zeile.titel.isEmpty ? "(ohne Titel)" : zeile.titel)
                            .font(.headline)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                        OrdnerStatusPille(text: viewModel.status(zeile), farbe: viewModel.ton(zeile).farbe)
                        if let kurz = viewModel.kurzfassung(zeile), zeile.differenz != nil {
                            Text(kurz).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("ordnerAbgleich.vorschau.detail.kopf")
            }
            if !viewModel.moeglicheEntscheidungen(zeile).isEmpty {
                Section("Entscheidung") {
                    OrdnerEntscheidungsMenu(viewModel: viewModel, zeile: zeile)
                    Text(viewModel.entscheidungsErklaerung(zeile.kennung))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("ordnerAbgleich.vorschau.detail.entscheidung")
                    if let sperre = viewModel.sperrHinweis(zeile) {
                        Label(sperre, systemImage: "lock")
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                            .accessibilityIdentifier("ordnerAbgleich.vorschau.detail.gesperrt")
                    }
                }
            }
            Section("Ort") {
                pfadZeile("Im Ordner", zeile.ordnerPfad)
                if zeile.appPfad != zeile.ordnerPfad {
                    pfadZeile("Nach der App", zeile.appPfad)
                }
                if zeile.standPfad != zeile.ordnerPfad, zeile.standPfad != zeile.appPfad {
                    pfadZeile("Beim letzten Abgleich", zeile.standPfad)
                }
                pfadZeile("Kennung", zeile.ohneKennung ? nil : zeile.kennung.text)
            }
            let hinweise = viewModel.detailHinweise(zeile)
            if !hinweise.isEmpty {
                Section { OrdnerHinweisZeilen(hinweise: hinweise) }
            }
            if case .abgelehnt(let grund) = zeile.einordnung {
                Section("Grund") {
                    Text(grund)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("ordnerAbgleich.vorschau.detail.grund")
                }
            }
            if let differenz = zeile.differenz, !differenz.istLeer {
                differenzSections(differenz)
            }
        }
        .navigationTitle(darstellung.bezeichnung)
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
    }

    @ViewBuilder
    private func pfadZeile(_ titel: String, _ pfad: String?) -> some View {
        if let pfad {
            VStack(alignment: .leading, spacing: 2) {
                Text(titel).font(.caption).foregroundStyle(.secondary)
                Text(pfad)
                    .font(.caption.monospaced())
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - Differenz

    @ViewBuilder
    private func differenzSections(_ differenz: OrdnerDifferenz) -> some View {
        if !differenz.felder.isEmpty {
            Section {
                ForEach(Array(differenz.felder.enumerated()), id: \.offset) { _, feld in
                    OrdnerFeldAenderungZeile(feld: feld)
                }
            } header: {
                Text("Felder")
            } footer: {
                Text("Oben die Fassung der \(OrdnerAbgleichVorschauViewModel.altSeite), unten die im \(OrdnerAbgleichVorschauViewModel.neuSeite).")
            }
        }
        if !differenz.listen.isEmpty {
            Section("Listen") {
                ForEach(Array(differenz.listen.enumerated()), id: \.offset) { _, liste in
                    OrdnerListenAenderungZeile(liste: liste)
                }
            }
        }
        ForEach(Array(differenz.texte.enumerated()), id: \.offset) { _, text in
            Section {
                OrdnerTextVergleichAnsicht(aenderung: text)
            } header: {
                Text(text.bezeichnung).textCase(nil)
            }
        }
    }
}

private struct OrdnerFeldAenderungZeile: View {
    let feld: OrdnerFeldAenderung

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(feld.feld).font(.subheadline.weight(.semibold))
            seite(OrdnerAbgleichVorschauViewModel.altSeite, feld.alt, farbe: .red)
            seite(OrdnerAbgleichVorschauViewModel.neuSeite, feld.neu, farbe: .green)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ordnerAbgleich.vorschau.detail.feld")
    }

    private func seite(_ titel: String, _ wert: String?, farbe: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(titel)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(farbe)
                .frame(width: 52, alignment: .leading)
            Text(wert ?? "—")
                .font(.caption)
                .foregroundStyle(wert == nil ? .tertiary : .primary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }
}

private struct OrdnerListenAenderungZeile: View {
    let liste: OrdnerListenAenderung

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(liste.liste).font(.subheadline.weight(.semibold))
            ForEach(Array(liste.entfernt.enumerated()), id: \.offset) { _, eintrag in
                Label { Text(eintrag).fixedSize(horizontal: false, vertical: true) } icon: {
                    Image(systemName: "minus.circle").foregroundStyle(.red)
                }
                .accessibilityLabel("Entfernt: \(eintrag)")
            }
            ForEach(Array(liste.hinzu.enumerated()), id: \.offset) { _, eintrag in
                Label { Text(eintrag).fixedSize(horizontal: false, vertical: true) } icon: {
                    Image(systemName: "plus.circle").foregroundStyle(.green)
                }
                .accessibilityLabel("Neu: \(eintrag)")
            }
            if liste.reihenfolgeGeaendert {
                Label("Reihenfolge geändert", systemImage: "arrow.up.arrow.down").foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .accessibilityIdentifier("ordnerAbgleich.vorschau.detail.liste")
    }
}

/// Zwei Fassungen eines Texts untereinander, geänderte Zeilen hervorgehoben. Lange
/// Vergleiche erst gekürzt; „Ganzen Text anzeigen“ zeigt alles.
struct OrdnerTextVergleichAnsicht: View {
    let aenderung: OrdnerTextAenderung
    @State private var vollstaendig = false

    var body: some View {
        let vergleich = OrdnerVorschauText.textVergleich(aenderung, vollstaendig: vollstaendig)
        VStack(alignment: .leading, spacing: 6) {
            Text(seitenText)
                .font(.caption)
                .foregroundStyle(.secondary)
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(vergleich.zeilen.enumerated()), id: \.offset) { _, zeile in
                    OrdnerTextVergleichZeileAnsicht(zeile: zeile)
                }
            }
            .textSelection(.enabled)
            if vergleich.istGekuerzt || vollstaendig {
                Button(vollstaendig ? "Gekürzt anzeigen" : "Ganzen Text anzeigen") {
                    vollstaendig.toggle()
                }
                .font(.caption)
                .accessibilityIdentifier("ordnerAbgleich.vorschau.detail.mehr")
            }
        }
        .accessibilityIdentifier("ordnerAbgleich.vorschau.detail.text")
    }

    private var seitenText: String {
        switch (aenderung.alt, aenderung.neu) {
        case (nil, _): "Nur im Ordner — neuer Text."
        case (_, nil): "Nur in der App — fehlt im Ordner."
        default: "Rot (−): Fassung der App · Grün (+): Fassung im Ordner"
        }
    }
}

private struct OrdnerTextVergleichZeileAnsicht: View {
    let zeile: OrdnerTextVergleichZeile

    var body: some View {
        switch zeile {
        case .gleich(let text):
            zeileText("  ", text, hintergrund: .clear, farbe: .secondary)
        case .entfernt(let text):
            zeileText("− ", text, hintergrund: .red.opacity(0.14), farbe: .primary)
                .accessibilityLabel("Fassung der App: \(text)")
        case .neu(let text):
            zeileText("+ ", text, hintergrund: .green.opacity(0.16), farbe: .primary)
                .accessibilityLabel("Fassung im Ordner: \(text)")
        case .auslassung(let anzahl):
            Text("⋯ \(anzahl) unveränderte Zeile\(anzahl == 1 ? "" : "n")")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .padding(.vertical, 2)
        }
    }

    private func zeileText(_ zeichen: String, _ text: String, hintergrund: Color, farbe: Color) -> some View {
        Text(zeichen + (text.isEmpty ? " " : text))
            .font(.caption.monospaced())
            .foregroundStyle(farbe)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(hintergrund)
    }
}
