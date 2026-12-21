//
//  OrdnerAbgleichVorschauAnsicht.swift
//  OrdnerAbgleichViewKit
//
//  Sheet „Vorschau“: Kopf mit Zählern, Stand, Neubeginn und Massenlösch-Warnung,
//  Gruppen je Einordnung, Detail je Zeile, Fußleiste mit Zusammenfassung und
//  „Anwenden“ bzw. „Neu berechnen“; Bestätigung vor Unwiderruflichem.
//

import SwiftUI
import OrdnerAbgleichCoreKit

struct OrdnerAbgleichVorschauAnsicht: View {
    @Bindable var viewModel: OrdnerAbgleichVorschauViewModel
    let schliessen: () -> Void
    @State private var fragtVerwerfen = false

    var body: some View {
        NavigationStack {
            List {
                kopfSection
                if let fehler = viewModel.listenFehler {
                    Section {
                        Text(fehler)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                            .accessibilityIdentifier("ordnerAbgleich.vorschau.fehler")
                    }
                }
                ForEach(viewModel.gruppen) { gruppe in
                    OrdnerVorschauGruppenAbschnitt(viewModel: viewModel, gruppe: gruppe)
                }
                if !viewModel.hinweise.isEmpty {
                    Section("Hinweise") {
                        OrdnerHinweisZeilen(hinweise: viewModel.hinweise)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) { fussleiste }
            .navigationTitle("Vorschau")
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") {
                        if viewModel.hatAenderungen { fragtVerwerfen = true } else { schliessen() }
                    }
                    .disabled(viewModel.laeuft)
                    .accessibilityIdentifier("ordnerAbgleich.vorschau.abbrechen")
                    .confirmationDialog(OrdnerAbgleichVorschauViewModel.verwerfenTitel,
                                        isPresented: $fragtVerwerfen, titleVisibility: .visible) {
                        Button("Verwerfen", role: .destructive, action: schliessen)
                            .accessibilityIdentifier("ordnerAbgleich.vorschau.verwerfen")
                        Button("Weiter bearbeiten", role: .cancel) {}
                    } message: {
                        Text(viewModel.verwerfenText)
                    }
                }
            }
            .navigationDestination(item: $viewModel.detailKennung) { kennung in
                if let zeile = viewModel.zeile(kennung) {
                    OrdnerAbgleichDetailAnsicht(viewModel: viewModel, zeile: zeile)
                }
            }
        }
        .alert(OrdnerAbgleichVorschauViewModel.bestaetigungsTitel, isPresented: $viewModel.zeigtBestaetigung) {
            Button("Anwenden", role: .destructive) {
                Task { await viewModel.bestaetigeUndWendeAn() }
            }
            .accessibilityIdentifier("ordnerAbgleich.vorschau.bestaetigung.anwenden")
            Button("Abbrechen", role: .cancel) {}
                .accessibilityIdentifier("ordnerAbgleich.vorschau.bestaetigung.abbrechen")
        } message: {
            Text(viewModel.bestaetigungsZeilen.joined(separator: "\n\n"))
        }
        .alert("In der App löschen?", isPresented: ausstehendeLoeschungGezeigt) {
            Button("In der App löschen", role: .destructive) { viewModel.bestaetigeAusstehendeLoeschung() }
                .accessibilityIdentifier("ordnerAbgleich.vorschau.loeschBestaetigung.loeschen")
            Button("Abbrechen", role: .cancel) { viewModel.verwirfAusstehendeLoeschung() }
                .accessibilityIdentifier("ordnerAbgleich.vorschau.loeschBestaetigung.abbrechen")
        } message: {
            Text(viewModel.ausstehendeLoeschungText ?? "")
        }
        .interactiveDismissDisabled(viewModel.istSchliessenGesperrt)
#if os(iOS)
        .presentationSizing(.page)
#else
        .frame(minWidth: 560, minHeight: 520)
#endif
    }

    /// Beide Knöpfe der zweiten Bestätigung setzen den Zustand selbst zurück.
    private var ausstehendeLoeschungGezeigt: Binding<Bool> {
        Binding(get: { viewModel.ausstehendeLoeschung != nil }, set: { _ in })
    }

    // MARK: - Kopf

    private var kopfSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                OrdnerVorschauZaehlerLeiste(zaehler: viewModel.kopfZaehler)
                Label {
                    Text(viewModel.standText).fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: viewModel.standIstUnbrauchbar ? "exclamationmark.triangle" : "clock.arrow.circlepath")
                        .foregroundStyle(viewModel.standIstUnbrauchbar ? .orange : .secondary)
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("ordnerAbgleich.vorschau.stand")
                if let neubeginn = viewModel.neubeginnHinweis {
                    Label {
                        Text(neubeginn).fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "arrow.counterclockwise.circle").foregroundStyle(.blue)
                    }
                    .font(.callout)
                    .accessibilityIdentifier("ordnerAbgleich.vorschau.neubeginn")
                }
                if let warnung = viewModel.loeschWarnung {
                    Label {
                        Text(warnung).bold().fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "exclamationmark.octagon.fill")
                    }
                    .foregroundStyle(.red)
                    .font(.callout)
                    .accessibilityIdentifier("ordnerAbgleich.vorschau.loeschWarnung")
                }
            }
        }
    }

    // MARK: - Fußleiste

    private var fussleiste: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch viewModel.fusszeile {
            case .fortschritt(let text):
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text(text).font(.callout).monospacedDigit()
                    }
                    if let anteil = viewModel.fortschrittAnteil {
                        ProgressView(value: anteil)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("ordnerAbgleich.vorschau.fortschritt")
            case .veraltet(let fehler), .fehler(let fehler):
                Text(fehler)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("ordnerAbgleich.vorschau.fehlerFuss")
            case .erklaerung(let text):
                Text(text)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("ordnerAbgleich.vorschau.zusammenfassung")
            }
            if viewModel.istVeraltet {
                Button {
                    Task { await viewModel.berechneNeu() }
                } label: {
                    Label("Neu berechnen", systemImage: "arrow.clockwise")
                        .bold()
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(viewModel.laeuft)
                .accessibilityIdentifier("ordnerAbgleich.vorschau.neuBerechnen")
            } else {
                Button {
                    Task { await viewModel.wendeAn() }
                } label: {
                    Text(viewModel.anwendenTitel)
                        .bold()
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!viewModel.kannAnwenden)
                .accessibilityIdentifier("ordnerAbgleich.vorschau.anwenden")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

/// Zähler je Gruppe im Kopf, umbrechend für schmale Breiten.
private struct OrdnerVorschauZaehlerLeiste: View {
    let zaehler: [(gruppe: OrdnerVorschauGruppe, anzahl: Int)]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { pillen }
            VStack(alignment: .leading, spacing: 6) { pillen }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ordnerAbgleich.vorschau.zaehler")
    }

    @ViewBuilder
    private var pillen: some View {
        ForEach(zaehler, id: \.gruppe) { eintrag in
            OrdnerStatusPille(text: "\(eintrag.anzahl) · \(eintrag.gruppe.titel)",
                              farbe: eintrag.gruppe.farbe, symbol: eintrag.gruppe.symbol)
        }
    }
}
