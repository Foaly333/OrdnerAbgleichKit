//
//  OrdnerVorschauGruppenAbschnitt.swift
//  OrdnerAbgleichViewKit
//
//  Eine Gruppe der Vorschau: einklappbarer Kopf mit Zähler, bei „herein“-Gruppen
//  „Alle“/„Keine“, bei Konflikten und Löschungen „Alle entscheiden“; Zeilen mit
//  Haken bzw. Entscheidungsmenü. „Wird hinausgeschrieben“ bei vielen Zeilen nur mit
//  Zählern je Art, die Liste aufklappbar.
//

import SwiftUI
import OrdnerAbgleichCoreKit

struct OrdnerVorschauGruppenAbschnitt: View {
    @Bindable var viewModel: OrdnerAbgleichVorschauViewModel
    let gruppe: OrdnerVorschauGruppe

    private var id: String { "ordnerAbgleich.vorschau.gruppe.\(gruppe.rawValue)" }

    var body: some View {
        Section {
            if !viewModel.istEingeklappt(gruppe) {
                Text(gruppe.hinweis(papierkorb: viewModel.papierkorb))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("\(id).hinweis")
                if gruppe == .hinaus, viewModel.hinausIstKompakt {
                    kompakteHinausListe
                } else {
                    zeilen
                }
            }
        } header: {
            kopf
        }
    }

    // MARK: - Kopf

    private var kopf: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                titelKnopf(mitZaehler: true)
                Spacer(minLength: 4)
                aktionen
            }
            VStack(alignment: .leading, spacing: 4) {
                titelKnopf(mitZaehler: false)
                HStack(spacing: 8) {
                    zaehler.padding(.leading, 18)
                    Spacer(minLength: 4)
                    aktionen
                }
            }
        }
        .font(.subheadline)
        .textCase(nil)
        .disabled(viewModel.laeuft)
    }

    private func titelKnopf(mitZaehler: Bool) -> some View {
        Button {
            withAnimation { viewModel.klappe(gruppe) }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: viewModel.istEingeklappt(gruppe) ? "chevron.right" : "chevron.down")
                    .font(.caption.weight(.semibold))
                    .frame(width: 12)
                Image(systemName: gruppe.symbol).foregroundStyle(gruppe.farbe)
                Text(gruppe.titel)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if mitZaehler { zaehler }
            }
            .fixedSize()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(gruppe.titel), \(viewModel.zaehlerText(gruppe))")
        .accessibilityValue(viewModel.istEingeklappt(gruppe) ? "eingeklappt" : "aufgeklappt")
        .accessibilityHint("Klappt die Gruppe ein oder auf.")
        .accessibilityIdentifier("\(id).kopf")
    }

    private var zaehler: some View {
        Text(viewModel.zaehlerText(gruppe))
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
    }

    @ViewBuilder
    private var aktionen: some View {
        if gruppe.istHerein, !viewModel.istEingeklappt(gruppe) {
            Button("Alle") { viewModel.waehleAlle(gruppe) }
                .fixedSize()
                .accessibilityLabel("Alle in „\(gruppe.titel)“ auswählen")
                .accessibilityIdentifier("\(id).alle")
            Button("Keine") { viewModel.waehleKeine(gruppe) }
                .fixedSize()
                .accessibilityLabel("Keine in „\(gruppe.titel)“ auswählen")
                .accessibilityIdentifier("\(id).keine")
        }
        let sammel = viewModel.sammelEntscheidungen(gruppe)
        if !sammel.isEmpty, !viewModel.istEingeklappt(gruppe) {
            Menu {
                ForEach(sammel) { entscheidung in
                    Button {
                        viewModel.entscheideAlle(gruppe, entscheidung)
                    } label: {
                        Label("Alle: \(entscheidung.titel)", systemImage: entscheidung.symbol)
                    }
                    .disabled(!viewModel.kannSammeln(entscheidung))
                    .accessibilityIdentifier("\(id).sammel.\(entscheidung.rawValue)")
                }
                Divider()
                Button("Alle offen lassen") { viewModel.entscheideAlle(gruppe, nil) }
                    .accessibilityIdentifier("\(id).sammel.offen")
            } label: {
                Label(OrdnerAbgleichVorschauViewModel.sammelTitel, systemImage: "checklist")
                    .lineLimit(1)
                    .fixedSize()
            }
            .accessibilityIdentifier("\(id).sammel")
        }
    }

    // MARK: - Zeilen

    @ViewBuilder
    private var zeilen: some View {
        if gruppe == .abgelehnt {
            abgelehntZeilen
        } else {
            ForEach(viewModel.zeilen(in: gruppe)) { zeile in
                OrdnerVorschauZeile(viewModel: viewModel, zeile: zeile)
            }
        }
    }

    /// Ursächliche Ablehnungen zuerst; Folge-Ablehnungen als eingeklappte Untergruppe
    /// mit Zähler (R14).
    @ViewBuilder
    private var abgelehntZeilen: some View {
        ForEach(viewModel.ursaechlicheAblehnungen) { zeile in
            OrdnerVorschauZeile(viewModel: viewModel, zeile: zeile)
        }
        if !viewModel.folgeAblehnungen.isEmpty {
            DisclosureGroup(isExpanded: $viewModel.folgeListeOffen) {
                Text(OrdnerAbgleichVorschauViewModel.folgeErklaerung)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(viewModel.folgeAblehnungen) { zeile in
                    OrdnerVorschauZeile(viewModel: viewModel, zeile: zeile)
                }
            } label: {
                Label(viewModel.folgeTitel, systemImage: "arrow.turn.down.right")
                    .font(.subheadline)
            }
            .accessibilityIdentifier("\(id).folgen")
        }
    }

    private var kompakteHinausListe: some View {
        Group {
            ForEach(viewModel.hinausZaehler, id: \.art) { eintrag in
                LabeledContent(eintrag.art) { Text("\(eintrag.anzahl)").monospacedDigit() }
            }
            DisclosureGroup(isExpanded: $viewModel.hinausListeOffen) {
                zeilen
            } label: {
                Text("Alle \(viewModel.anzahl(.hinaus)) Objekte zeigen")
            }
            .accessibilityIdentifier("\(id).liste")
        }
    }
}

// MARK: - Zeile

/// Eine Zeile: Haken (nur „herein“), Symbol der Art, Titel, Pfad in Kurzform, Status
/// und Kurzfassung, darunter ggf. das Entscheidungsmenü; Tippen öffnet das Detail.
/// Alle Texte werden erst hier, also nur für sichtbare Zeilen, gerechnet.
struct OrdnerVorschauZeile: View {
    let viewModel: OrdnerAbgleichVorschauViewModel
    let zeile: OrdnerPlanZeile

    var body: some View {
        let ausgewaehlt: Bool? = zeile.istWaehlbar ? viewModel.istAusgewaehlt(zeile.kennung) : nil
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                if let ausgewaehlt {
                    Button {
                        viewModel.wechsle(zeile.kennung)
                    } label: {
                        Image(systemName: ausgewaehlt ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(ausgewaehlt ? Color.accentColor : .secondary)
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.laeuft)
                    .accessibilityLabel("„\(titel)“ einlesen")
                    .accessibilityValue(ausgewaehlt ? "ausgewählt" : "nicht ausgewählt")
                    .accessibilityAddTraits(ausgewaehlt ? .isSelected : [])
                    .accessibilityIdentifier("ordnerAbgleich.vorschau.zeile.haken")
                }
                detailKnopf
            }
            if !viewModel.moeglicheEntscheidungen(zeile).isEmpty {
                OrdnerEntscheidungsMenu(viewModel: viewModel, zeile: zeile)
                    .padding(.leading, 32)
            }
            if let sperre = viewModel.sperrHinweis(zeile) {
                Label(sperre, systemImage: "lock")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 32)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("ordnerAbgleich.vorschau.zeile.gesperrt")
            }
            // R17: bei den aktuell gewählten Entscheidungen nicht übernehmbar.
            if let grund = viewModel.nichtUebernommenHinweis(zeile.kennung) {
                Label(grund, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .padding(.leading, 32)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("ordnerAbgleich.vorschau.zeile.nichtUebernommen")
            }
        }
        .opacity(ausgewaehlt == false ? 0.6 : 1)
    }

    private var titel: String { zeile.titel.isEmpty ? "(ohne Titel)" : zeile.titel }

    private var detailKnopf: some View {
        let darstellung = viewModel.darstellung(zeile)
        let status = viewModel.status(zeile)
        let ton = viewModel.ton(zeile)
        let kurz = viewModel.kurzfassung(zeile)
        return Button {
            viewModel.zeigeDetail(zeile.kennung)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: darstellung.symbol)
                    .foregroundStyle(ton.farbe)
                    .frame(width: 22)
                    .padding(.top, 2)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(titel)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    if let pfad = viewModel.pfad(zeile) {
                        Text(pfad)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .truncationMode(.middle)
                    }
                    HStack(spacing: 6) {
                        OrdnerStatusPille(text: status, farbe: ton.farbe)
                        if let kurz {
                            Text(kurz)
                                .font(.caption)
                                .foregroundStyle(ton == .fehler ? .red : .secondary)
                                .lineLimit(ton == .fehler ? 3 : 2)
                        }
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 4)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(darstellung.bezeichnung) „\(titel)“, \(status)\(kurz.map { ", \($0)" } ?? "")")
        .accessibilityHint("Zeigt die Einzelheiten.")
        .accessibilityIdentifier("ordnerAbgleich.vorschau.zeile")
    }
}

// MARK: - Entscheidung

/// Auswahlmenü der Entscheidung einer Zeile; ohne Entscheidung steht sichtbar
/// darunter, dass die Zeile unangetastet bleibt.
struct OrdnerEntscheidungsMenu: View {
    let viewModel: OrdnerAbgleichVorschauViewModel
    let zeile: OrdnerPlanZeile

    var body: some View {
        let moeglich = viewModel.moeglicheEntscheidungen(zeile)
        let aktuell = viewModel.entscheidung(zeile.kennung)
        VStack(alignment: .leading, spacing: 3) {
            Menu {
                ForEach(moeglich) { entscheidung in
                    Button {
                        viewModel.entscheide(zeile.kennung, entscheidung)
                    } label: {
                        Label(entscheidung.titel, systemImage: aktuell == entscheidung ? "checkmark" : entscheidung.symbol)
                    }
                    .accessibilityIdentifier("ordnerAbgleich.vorschau.entscheidung.\(entscheidung.rawValue)")
                }
                Divider()
                Button {
                    viewModel.entscheide(zeile.kennung, nil)
                } label: {
                    Label(OrdnerAbgleichVorschauViewModel.offenTitel, systemImage: aktuell == nil ? "checkmark" : "minus.circle")
                }
                .accessibilityIdentifier("ordnerAbgleich.vorschau.entscheidung.offen")
            } label: {
                Label(viewModel.entscheidungsTitel(zeile.kennung), systemImage: aktuell?.symbol ?? "questionmark.circle")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(aktuell?.istLoeschung == true ? .red : (aktuell == nil ? .secondary : Color.accentColor))
            }
            .menuStyle(.button)
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(viewModel.laeuft)
            .accessibilityLabel("Entscheidung für „\(zeile.titel)“")
            .accessibilityValue(viewModel.entscheidungsTitel(zeile.kennung))
            .accessibilityIdentifier("ordnerAbgleich.vorschau.zeile.entscheidung")
            if aktuell == nil {
                Text("Ohne Entscheidung: bleibt unangetastet")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("ordnerAbgleich.vorschau.zeile.offen")
            }
        }
    }
}
