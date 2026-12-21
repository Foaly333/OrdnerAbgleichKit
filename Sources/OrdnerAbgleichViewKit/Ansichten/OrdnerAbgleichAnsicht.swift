//
//  OrdnerAbgleichAnsicht.swift
//  OrdnerAbgleichViewKit
//
//  Fertige Einstiegsansicht des Ordner-Abgleichs: Ordner wählen, wechseln und
//  vergessen, „Abgleichen…“ mit Vorschau, „In Ordner schreiben“, „Neu beginnen…“,
//  Fortschritt, Fehler, Ergebnis des letzten Laufs. Eine App bettet sie mit einer
//  Zeile ein (Anleitung: `docs/referenz/ordner-abgleich.md`, „Vorschau-UI einbetten“).
//

import SwiftUI
import UniformTypeIdentifiers
import OrdnerAbgleichCoreKit

/// Der Ordner-Abgleich einer App als fertige Ansicht (eine `Form`, für einen
/// `NavigationStack` gedacht).
///
/// ```swift
/// NavigationLink("Ordner-Abgleich") {
///     OrdnerAbgleichAnsicht(domaene: meineDomaene)
/// }
/// ```
public struct OrdnerAbgleichAnsicht: View {

    @State private var viewModel: OrdnerAbgleichViewModel
    private let erklaerung: String?

    /// Mit einem vom Nutzer gewählten Ordner (Dateiauswahl, Bookmark über `zugriff`).
    /// - Parameters:
    ///   - domaene: die Andockstelle der App.
    ///   - zugriff: merkt sich den Ordner; Standard: Bookmark in `UserDefaults`.
    ///   - standStore: Ablage der Abgleichsstände; Standard: Application Support.
    ///   - erklaerung: Fußtext unter „Ordner“ — was die App in den Ordner schreibt.
    public init<Domaene: OrdnerAbgleichDomaene>(
        domaene: Domaene,
        zugriff: any OrdnerZugriffProtocol = OrdnerZugriff(),
        standStore: any OrdnerAbgleichStandStoreProtocol = OrdnerAbgleichStandStore(),
        erklaerung: String? = nil
    ) {
        self.init(viewModel: OrdnerAbgleichViewModel(domaene: domaene, zugriff: zugriff, standStore: standStore),
                  erklaerung: erklaerung)
    }

    /// Mit einem fest vorgegebenen Ordner, ohne Dateiauswahl — für die Prüfung im
    /// Simulator (DEBUG) und für Vorschauen. Fehlt der Ordner, wird er angelegt.
    public init<Domaene: OrdnerAbgleichDomaene>(
        domaene: Domaene,
        festerOrdner: URL,
        standStore: any OrdnerAbgleichStandStoreProtocol = OrdnerAbgleichStandStore(),
        erklaerung: String? = nil
    ) {
        self.init(viewModel: OrdnerAbgleichViewModel(domaene: domaene, festerOrdner: festerOrdner, standStore: standStore),
                  erklaerung: erklaerung)
    }

    /// Mit einem ViewModel, das die App selbst hält (mehrere Stellen, ein Zustand).
    public init(viewModel: OrdnerAbgleichViewModel, erklaerung: String? = nil) {
        _viewModel = State(initialValue: viewModel)
        self.erklaerung = erklaerung
    }

    public var body: some View {
        Form {
            ordnerSection
            abgleichSection
            if let fehler = viewModel.fehlermeldung {
                Section("Fehler") {
                    Label {
                        Text(fehler)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                    }
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("ordnerAbgleich.fehler")
                }
            }
            if let ergebnis = viewModel.letztesAnwendeErgebnis {
                OrdnerAnwendeErgebnisAbschnitt(
                    ergebnis: ergebnis,
                    zeitText: viewModel.letzterLaufText,
                    uebersprungen: viewModel.uebersprungenTexte,
                    papierkorb: viewModel.papierkorbPfade,
                    offenGeblieben: viewModel.offenGebliebenText,
                    hinweise: viewModel.anwendeHinweise
                )
            }
            if let ergebnis = viewModel.letztesErgebnis {
                OrdnerSchreibErgebnisAbschnitt(
                    ergebnis: ergebnis,
                    zeitText: viewModel.letzterLaufText,
                    unangetastet: viewModel.unangetastetAufschluesselung
                )
            }
        }
        .navigationTitle("Ordner-Abgleich")
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .fileImporter(isPresented: $viewModel.zeigtAuswahl, allowedContentTypes: [.folder]) { ergebnis in
            viewModel.ordnerGewaehlt(ergebnis)
        }
        .sheet(isPresented: Binding(
            get: { viewModel.vorschau != nil },
            set: { if !$0 { viewModel.schliesseVorschau() } }
        )) {
            if let vorschau = viewModel.vorschau {
                OrdnerAbgleichVorschauAnsicht(viewModel: vorschau) { viewModel.schliesseVorschau() }
            }
        }
        .onAppear { viewModel.erscheint() }
    }

    // MARK: - Ordner

    private var ordnerSection: some View {
        Section {
            ordnerZeile
            if viewModel.ordnerIstWaehlbar {
                Button {
                    viewModel.zeigtAuswahl = true
                } label: {
                    Label(viewModel.hatGemerktenOrdner ? "Anderen Ordner wählen…" : "Ordner wählen…",
                          systemImage: "folder.badge.plus")
                        .ordnerKnopfFarbe(aktiv: !viewModel.laeuft)
                }
                .disabled(viewModel.laeuft)
                .accessibilityIdentifier("ordnerAbgleich.waehlen")

                if viewModel.hatGemerktenOrdner {
                    Button("Ordner vergessen", role: .destructive) {
                        viewModel.zeigtVergessenRueckfrage = true
                    }
                    .disabled(viewModel.laeuft)
                    .accessibilityIdentifier("ordnerAbgleich.vergessen")
                    // Am Knopf, nicht an der Form: Als Popover zeigt der Pfeil sonst ins Leere.
                    .confirmationDialog("Ordner vergessen?", isPresented: $viewModel.zeigtVergessenRueckfrage,
                                        titleVisibility: .visible) {
                        Button("Vergessen", role: .destructive) { viewModel.vergiss() }
                            .accessibilityIdentifier("ordnerAbgleich.vergessen.bestaetigen")
                        Button("Abbrechen", role: .cancel) {}
                    } message: {
                        Text(Self.vergessenErklaerung)
                    }
                }
            }
        } header: {
            Text("Ordner")
        } footer: {
            Text(erklaerung ?? Self.ordnerErklaerung)
        }
    }

    @ViewBuilder
    private var ordnerZeile: some View {
        switch viewModel.ordnerStatus {
        case .keiner:
            Text("Kein Ordner gewählt.")
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("ordnerAbgleich.pfad")
        case .gewaehlt(let pfad, let imAppContainer):
            VStack(alignment: .leading, spacing: 6) {
                Label {
                    Text(pfad)
                        .font(.callout.monospaced())
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                } icon: {
                    Image(systemName: "folder")
                }
                .accessibilityLabel("Gewählter Ordner: \(pfad)")
                .accessibilityIdentifier("ordnerAbgleich.pfad")
                if !viewModel.ordnerIstWaehlbar {
                    Text("Fest vorgegebener Ordner (Prüfung)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("ordnerAbgleich.festerOrdner")
                }
                if imAppContainer {
                    Label {
                        Text("Dieser Ordner liegt im Container der App — andere Programme wie Git finden ihn dort kaum. Besser einen Ordner außerhalb wählen.")
                            .font(.footnote)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                    .accessibilityIdentifier("ordnerAbgleich.hinweisAppContainer")
                }
            }
        case .nichtErreichbar(let meldung):
            Label {
                Text(meldung).fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "folder.badge.questionmark").foregroundStyle(.red)
            }
            .accessibilityIdentifier("ordnerAbgleich.nichtErreichbar")
        }
    }

    // MARK: - Abgleich

    private var abgleichSection: some View {
        Section {
            Button {
                Task { await viewModel.starteAbgleich() }
            } label: {
                HStack {
                    Label("Abgleichen…", systemImage: "arrow.triangle.2.circlepath")
                        .bold()
                        .ordnerKnopfFarbe(aktiv: viewModel.kannAbgleichen)
                    Spacer()
                    if viewModel.laeuft {
                        ProgressView().accessibilityIdentifier("ordnerAbgleich.fortschritt")
                    }
                }
            }
            .disabled(!viewModel.kannAbgleichen)
            .accessibilityHint("Vergleicht App und Ordner und zeigt vor dem Anwenden eine Vorschau.")
            .accessibilityIdentifier("ordnerAbgleich.abgleichen")

            if let text = viewModel.fortschrittText {
                VStack(alignment: .leading, spacing: 6) {
                    Text(text).font(.callout).monospacedDigit()
                    if let anteil = viewModel.fortschrittAnteil {
                        ProgressView(value: anteil)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("ordnerAbgleich.fortschrittText")
            }

            if let meldung = viewModel.abgleichMeldung {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(meldung).fixedSize(horizontal: false, vertical: true)
                        if let zeitpunkt = viewModel.abgleichMeldungZeitpunkt {
                            Text("Geprüft um \(zeitpunkt.formatted(date: .omitted, time: .shortened)).")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                } icon: {
                    Image(systemName: "checkmark.circle").foregroundStyle(.green)
                }
                .accessibilityIdentifier("ordnerAbgleich.nichtsAbzugleichen")
            }

            Button {
                Task { await viewModel.schreibeInOrdner() }
            } label: {
                Label("In Ordner schreiben", systemImage: "square.and.arrow.down.on.square")
                    .ordnerKnopfFarbe(aktiv: viewModel.kannSchreiben)
            }
            .disabled(!viewModel.kannSchreiben)
            .accessibilityHint("Schreibt den Bestand in den Ordner; außen Geändertes bleibt unangetastet.")
            .accessibilityIdentifier("ordnerAbgleich.schreiben")

            if let stand = viewModel.standAnzeige {
                Label {
                    Text(stand).fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "clock.arrow.circlepath")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("ordnerAbgleich.stand")

                Button("Neu beginnen…", role: .destructive) {
                    viewModel.zeigtNeuBeginnenRueckfrage = true
                }
                .disabled(!viewModel.kannNeuBeginnen)
                .accessibilityIdentifier("ordnerAbgleich.neuBeginnen")
                .confirmationDialog("Neu beginnen?", isPresented: $viewModel.zeigtNeuBeginnenRueckfrage,
                                    titleVisibility: .visible) {
                    Button("Stand verwerfen", role: .destructive) { viewModel.beginneNeu() }
                        .accessibilityIdentifier("ordnerAbgleich.neuBeginnen.bestaetigen")
                    Button("Abbrechen", role: .cancel) {}
                } message: {
                    Text(Self.neuBeginnenErklaerung)
                }
            }
        } header: {
            Text("Abgleich")
        } footer: {
            Text(abgleichErklaerung)
        }
    }

    // MARK: - Texte

    static let ordnerErklaerung = "Die App schreibt ihren Bestand als Dateien in diesen Ordner; dort können Menschen oder eine KI ihn lesen und ändern. Geeignet ist zum Beispiel ein Git-Repository."

    static let vergessenErklaerung = "Die App merkt sich den Ordner nicht mehr und verwirft den gemerkten Stand des letzten Abgleichs. Die Dateien darin bleiben unverändert. Wird derselbe Ordner wieder gewählt, gilt beim nächsten Abgleich alles, was auf beiden Seiten verschieden ist, als Konflikt."

    static let neuBeginnenErklaerung = "Der gemerkte Stand des letzten Abgleichs wird verworfen. Danach gilt beim nächsten Abgleich alles, was auf beiden Seiten verschieden ist, als Konflikt; ein leerer Ordner wird einfach neu beschrieben. Bestand und Dateien bleiben unverändert."

    private var abgleichErklaerung: String {
        "„Abgleichen…“ vergleicht Bestand und Ordner und zeigt vor dem Anwenden, was eingelesen und was hinausgeschrieben würde. „In Ordner schreiben“ schreibt nur hinaus; was außen geändert wurde, bleibt dabei unangetastet. Konflikte und Löschungen bleiben ohne Entscheidung unangetastet. Was die App im Ordner entfernt oder überschreibt, legt sie in den Ordner \(viewModel.papierkorb)/."
    }
}
