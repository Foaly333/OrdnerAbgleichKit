//
//  OrdnerAbgleichBausteine.swift
//  OrdnerAbgleichViewKit
//
//  Kleine Bausteine der Ansichten: Status-Pille, Hinweiszeilen, aufklappbare
//  Pfadliste, Farben je Gruppe und Ton.
//

import SwiftUI
import OrdnerAbgleichCoreKit

/// Kurzer Status als farbige Pille.
struct OrdnerStatusPille: View {
    let text: String
    let farbe: Color
    var symbol: String?

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).imageScale(.small) }
            Text(text).lineLimit(1)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(farbe)
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(farbe.opacity(0.14), in: .capsule)
    }
}

/// Hinweise als Zeilen mit Info-Symbol.
struct OrdnerHinweisZeilen: View {
    let hinweise: [String]

    var body: some View {
        ForEach(Array(hinweise.enumerated()), id: \.offset) { _, hinweis in
            Label {
                Text(hinweis).fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "info.circle").foregroundStyle(.secondary)
            }
            .accessibilityIdentifier("ordnerAbgleich.hinweis")
        }
    }
}

/// Zähler mit aufklappbarer Liste von Pfaden.
struct OrdnerPfadListe: View {
    let titel: String
    let pfade: [String]
    let id: String
    var schrift: Font = .caption.monospaced()

    var body: some View {
        if pfade.isEmpty {
            LabeledContent(titel) { Text("0").monospacedDigit() }
                .accessibilityIdentifier(id)
        } else {
            DisclosureGroup {
                ForEach(Array(pfade.enumerated()), id: \.offset) { _, pfad in
                    Text(pfad)
                        .font(schrift)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            } label: {
                LabeledContent(titel) { Text("\(pfade.count)").monospacedDigit() }
            }
            .accessibilityIdentifier(id)
        }
    }
}

extension OrdnerVorschauGruppe {
    var farbe: Color {
        switch self {
        case .hereinNeu: .green
        case .hereinGeaendert: .blue
        case .hereinVerschoben: .purple
        case .konflikte, .aussenGeloescht, .inAppGeloescht: .orange
        case .abgelehnt: .red
        case .hinaus: .teal
        case .nichtUebernommen: .secondary
        }
    }
}

extension OrdnerVorschauTon {
    var farbe: Color {
        switch self {
        case .neu: .green
        case .geaendert: .blue
        case .verschoben: .purple
        case .hinaus: .teal
        case .warnung: .orange
        case .fehler: .red
        case .neutral: .secondary
        }
    }
}

extension View {
    /// Ein `Label` in einer Form behält gesperrt seine Akzentfarbe; hier wird es grau.
    func ordnerKnopfFarbe(aktiv: Bool) -> some View {
        foregroundStyle(aktiv ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
    }
}
