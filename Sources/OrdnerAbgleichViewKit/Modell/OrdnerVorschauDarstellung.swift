//
//  OrdnerVorschauDarstellung.swift
//  OrdnerAbgleichViewKit
//
//  Texte und Gruppen der Abgleichsvorschau: Gruppe je Einordnung, Status je Zeile,
//  Kurzfassung einer Differenz, zeilenweiser Textvergleich. Reine Funktionen ohne UI.
//  Vorlage: `OrdnerVorschauDarstellung` des MaterialOrganizers, ohne dessen Arten.
//

import Foundation
import OrdnerAbgleichCoreKit

/// Gruppe der Vorschau, in der Reihenfolge der Anzeige.
nonisolated enum OrdnerVorschauGruppe: String, CaseIterable, Identifiable, Sendable {
    case hereinNeu
    case hereinGeaendert
    case hereinVerschoben
    case konflikte
    case aussenGeloescht
    case inAppGeloescht
    case abgelehnt
    case hinaus
    case nichtUebernommen

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .hereinNeu: "Neu im Ordner"
        case .hereinGeaendert: "Im Ordner geändert"
        case .hereinVerschoben: "Im Ordner verschoben"
        case .konflikte: "Konflikte"
        case .aussenGeloescht: "Außen gelöscht"
        case .inAppGeloescht: "In der App gelöscht"
        case .abgelehnt: "Abgelehnt"
        case .hinaus: "Wird hinausgeschrieben"
        case .nichtUebernommen: "Nicht übernommen"
        }
    }

    var symbol: String {
        switch self {
        case .hereinNeu: "plus.square.on.square"
        case .hereinGeaendert: "square.and.arrow.down"
        case .hereinVerschoben: "arrow.left.arrow.right.square"
        case .konflikte: "exclamationmark.2"
        case .aussenGeloescht: "folder.badge.minus"
        case .inAppGeloescht: "trash"
        case .abgelehnt: "xmark.octagon"
        case .hinaus: "square.and.arrow.up"
        case .nichtUebernommen: "arrow.uturn.backward"
        }
    }

    /// Zeilen dieser Gruppe haben einen Haken (wählbar).
    var istHerein: Bool {
        switch self {
        case .hereinNeu, .hereinGeaendert, .hereinVerschoben: true
        default: false
        }
    }

    /// Erklärung unter der Gruppe.
    func hinweis(papierkorb: String) -> String {
        switch self {
        case .hereinNeu, .hereinGeaendert, .hereinVerschoben:
            "Wird in die App eingelesen. Abgewählte Zeilen bleiben in der App und im Ordner unverändert."
        case .konflikte:
            "In App und Ordner verschieden geändert: „App behalten“ oder „Ordner übernehmen“. Ohne Entscheidung bleibt die Zeile unangetastet."
        case .aussenGeloescht:
            "Im Ordner entfernt, in der App noch vorhanden: „In der App löschen“ oder „Wieder hinausschreiben“. Ohne Entscheidung bleibt die Zeile unangetastet."
        case .inAppGeloescht:
            "In der App gelöscht, im Ordner noch vorhanden: „Im Ordner entfernen“ (in den Papierkorb-Ordner \(papierkorb)/) oder „Wieder einlesen“. Ohne Entscheidung bleibt die Zeile unangetastet."
        case .abgelehnt:
            "Diese Dateien verletzen das Ordnerformat. Sie werden weder eingelesen noch überschrieben; der übrige Abgleich bleibt möglich."
        case .hinaus:
            "Nur zur Information: Die App schreibt ihre Fassung in den Ordner."
        case .nichtUebernommen:
            "Außen wurde nur geändert, was die App nicht einliest (Lesehilfen wie Titel in Verweisen). Die Fassung der App wird zurückgeschrieben."
        }
    }

    /// Die Gruppe einer Einordnung; `nil` für unveränderte Zeilen.
    static func gruppe(von einordnung: OrdnerEinordnung) -> OrdnerVorschauGruppe? {
        switch einordnung {
        case .unveraendert: nil
        case .herein(.neu): .hereinNeu
        case .herein(.geaendert): .hereinGeaendert
        case .herein(.verschoben), .herein(.verschobenUndGeaendert): .hereinVerschoben
        case .hinaus: .hinaus
        case .konflikt: .konflikte
        case .aussenGeloescht: .aussenGeloescht
        case .inAppGeloescht: .inAppGeloescht
        case .abgelehnt: .abgelehnt
        case .nichtUebernommen: .nichtUebernommen
        }
    }
}

/// Farbton eines Status — die Ansicht übersetzt ihn in eine Farbe.
nonisolated enum OrdnerVorschauTon: Sendable, Equatable {
    case neu, geaendert, verschoben, hinaus, warnung, fehler, neutral
}

/// Eine Zeile des Textvergleichs.
nonisolated enum OrdnerTextVergleichZeile: Sendable, Equatable {
    case gleich(String)
    case entfernt(String)
    case neu(String)
    /// So viele unveränderte Zeilen sind ausgelassen.
    case auslassung(Int)

    var istGeaendert: Bool {
        switch self {
        case .entfernt, .neu: true
        case .gleich, .auslassung: false
        }
    }
}

nonisolated enum OrdnerVorschauText {

    /// Feld der Standard-Differenz für das Elternobjekt.
    static let lageFeld = "Lage"

    // MARK: - Status

    /// Kurzer Status einer Zeile („neu“, „geändert“, „Konflikt“ …).
    static func status(_ einordnung: OrdnerEinordnung) -> String {
        switch einordnung {
        case .unveraendert: "unverändert"
        case .herein(.neu): "neu"
        case .herein(.geaendert): "geändert"
        case .herein(.verschoben): "verschoben"
        case .herein(.verschobenUndGeaendert): "verschoben, geändert"
        case .hinaus(.neu): "neu in der App"
        case .hinaus(.geaendert): "in der App geändert"
        case .hinaus(.umbenennen): "Name wird zurückgesetzt"
        case .hinaus(.wiederherstellen): "Datei wiederhergestellt"
        case .konflikt: "Konflikt"
        case .aussenGeloescht(let appGeaendert): appGeaendert ? "außen gelöscht, in der App geändert" : "außen gelöscht"
        case .inAppGeloescht(let ordnerGeaendert): ordnerGeaendert ? "in der App gelöscht, außen geändert" : "in der App gelöscht"
        case .abgelehnt: "abgelehnt"
        case .nichtUebernommen: "nur Lesehilfe geändert"
        }
    }

    static func ton(_ einordnung: OrdnerEinordnung) -> OrdnerVorschauTon {
        switch einordnung {
        case .unveraendert: .neutral
        case .herein(.neu): .neu
        case .herein(.geaendert): .geaendert
        case .herein(.verschoben), .herein(.verschobenUndGeaendert): .verschoben
        case .hinaus: .hinaus
        case .konflikt, .aussenGeloescht, .inAppGeloescht: .warnung
        case .abgelehnt: .fehler
        case .nichtUebernommen: .neutral
        }
    }

    /// Der Pfad, unter dem die Zeile im Ordner liegt bzw. liegen wird.
    static func pfad(_ zeile: OrdnerPlanZeile) -> String? {
        switch zeile.einordnung {
        case .hinaus, .inAppGeloescht: zeile.appPfad ?? zeile.ordnerPfad ?? zeile.standPfad
        case .aussenGeloescht: zeile.standPfad ?? zeile.appPfad
        default: zeile.ordnerPfad ?? zeile.appPfad ?? zeile.standPfad
        }
    }

    /// Höchstlänge des Elternordners in der Kurzform; länger wird in der Mitte gekürzt.
    static let elternHoechstlaenge = 24
    /// Höchstlänge des Dateinamens in der Kurzform; länger wird hinten vor der Endung gekürzt.
    static let nameHoechstlaenge = 36

    /// Kurzform eines Pfads für die Zeile: Elternordner und Name, also die letzten
    /// zwei Teile. Wurde vorn etwas weggelassen, beginnt sie mit `…/`. Der volle Pfad
    /// steht im Detail. Elternordner und Name werden getrennt gekürzt, damit der
    /// Elternordner nie wegfällt.
    static func kurzPfad(_ pfad: String) -> String {
        var teile = pfad.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard let name = teile.popLast() else { return "" }
        let kurzName = kuerzeHinten(name, auf: nameHoechstlaenge)
        guard let eltern = teile.popLast() else { return kurzName }
        let kurzEltern = kuerzeMitte(eltern, auf: elternHoechstlaenge)
        return (teile.isEmpty ? "" : "…/") + kurzEltern + "/" + kurzName
    }

    /// Kürzt in der Mitte: Anfang und Ende bleiben, dazwischen `…`.
    static func kuerzeMitte(_ text: String, auf laenge: Int) -> String {
        guard text.count > laenge, laenge > 2 else { return text }
        let rest = laenge - 1
        let vorn = (rest + 1) / 2
        return String(text.prefix(vorn)) + "…" + String(text.suffix(rest - vorn))
    }

    /// Kürzt hinten, vor einer kurzen Endung: `Sehr langer Titel….yaml`.
    static func kuerzeHinten(_ text: String, auf laenge: Int) -> String {
        guard text.count > laenge else { return text }
        var endung = ""
        if let punkt = text.lastIndex(of: "."), punkt != text.startIndex,
           text.distance(from: punkt, to: text.endIndex) <= 8 {
            endung = String(text[punkt...])
        }
        let stamm = text.dropLast(endung.count)
        let platz = max(laenge - endung.count - 1, 4)
        return String(stamm.prefix(platz)).trimmingCharacters(in: .whitespaces) + "…" + endung
    }

    /// „nach „Ziel““ für eine verschobene Zeile, aus dem Feld „Lage“ der Differenz;
    /// ohne Elternobjekt „an die oberste Ebene“. `nil`, wenn die Differenz keine Lage nennt.
    static func ziel(_ differenz: OrdnerDifferenz?) -> String? {
        guard let feld = differenz?.felder.first(where: { $0.feld == lageFeld }) else { return nil }
        guard let neu = feld.neu else { return "an die oberste Ebene" }
        // Format der Standard-Differenz: „Titel“ (Kennung) oder nur die Kennung.
        if neu.hasPrefix("„"), let ende = neu.firstIndex(of: "“") {
            return "nach " + String(neu[...ende])
        }
        return "nach " + String(neu.prefix(8)) + "…"
    }

    /// Kurzfassung einer verschobenen Zeile: Ziel vorn, dann die übrigen Änderungen.
    static func kurzfassungVerschoben(_ differenz: OrdnerDifferenz?) -> String? {
        let teile = [ziel(differenz), kurzfassung(differenz)].compactMap { $0 }
        return teile.isEmpty ? nil : teile.joined(separator: ", ")
    }

    // MARK: - Kurzfassung

    /// Kurzfassung einer Differenz, z. B. „3 Felder, 1 Text, 1 Eintrag entfernt“. Die
    /// Lage zählt nicht als Feld — das sagt der Status („verschoben“). Bei einem
    /// neuen Objekt nur der Umfang; `nil`, wenn nichts zu sagen ist.
    static func kurzfassung(_ differenz: OrdnerDifferenz?, istNeu: Bool = false) -> String? {
        guard let differenz else { return nil }
        if istNeu {
            var teile: [String] = []
            let texte = differenz.texte.filter { $0.neu != nil }.count
            if texte > 0 { teile.append(anzahl(texte, ("Text", "Texte"))) }
            for liste in differenz.listen where !liste.hinzu.isEmpty {
                teile.append(anzahl(liste.hinzu.count, ("Eintrag", "Einträge")) + " in „\(liste.liste)“")
            }
            return teile.isEmpty ? nil : teile.joined(separator: ", ")
        }
        var teile: [String] = []
        let felder = differenz.felder.filter { $0.feld != lageFeld }
        if !felder.isEmpty { teile.append(anzahl(felder.count, ("Feld", "Felder"))) }
        if !differenz.texte.isEmpty { teile.append(anzahl(differenz.texte.count, ("Text", "Texte"))) }
        for liste in differenz.listen {
            if !liste.hinzu.isEmpty { teile.append(anzahl(liste.hinzu.count, ("Eintrag", "Einträge")) + " neu") }
            if !liste.entfernt.isEmpty { teile.append(anzahl(liste.entfernt.count, ("Eintrag", "Einträge")) + " entfernt") }
            if liste.reihenfolgeGeaendert { teile.append("Reihenfolge in „\(liste.liste)“") }
        }
        return teile.isEmpty ? nil : teile.joined(separator: ", ")
    }

    static func anzahl(_ n: Int, _ wort: (String, String)) -> String {
        "\(n) \(n == 1 ? wort.0 : wort.1)"
    }

    /// Anzahl mit Bezeichnung der Art („1 Notiz“, „3 Notizen“).
    static func anzahl(_ n: Int, _ darstellung: OrdnerArtDarstellung) -> String {
        anzahl(n, (darstellung.bezeichnung, darstellung.mehrzahl))
    }

    /// Anzahl im Dativ nach „in“ („in 1 Tag“, „in 18 Tagen“).
    static func anzahlDativ(_ n: Int, _ darstellung: OrdnerArtDarstellung) -> String {
        anzahl(n, (darstellung.bezeichnung, darstellung.mehrzahlDativ))
    }

    /// „a, b und c“.
    static func aufzaehlung(_ teile: [String]) -> String {
        guard teile.count > 1, let letzter = teile.last else { return teile.first ?? "" }
        return teile.dropLast().joined(separator: ", ") + " und " + letzter
    }

    // MARK: - Textvergleich

    /// Zeilenweiser Vergleich zweier Fassungen über `CollectionDifference`.
    /// `nil` auf einer Seite heißt: Text gibt es dort nicht.
    static func vergleiche(alt: String?, neu: String?) -> [OrdnerTextVergleichZeile] {
        let altZeilen = alt.map(zeilen) ?? []
        let neuZeilen = neu.map(zeilen) ?? []
        let differenz = neuZeilen.difference(from: altZeilen)
        var entfernt = Set<Int>()
        var eingefuegt = Set<Int>()
        for aenderung in differenz {
            switch aenderung {
            case .remove(let offset, _, _): entfernt.insert(offset)
            case .insert(let offset, _, _): eingefuegt.insert(offset)
            }
        }
        var ergebnis: [OrdnerTextVergleichZeile] = []
        var i = 0
        var j = 0
        while i < altZeilen.count || j < neuZeilen.count {
            if i < altZeilen.count, entfernt.contains(i) {
                ergebnis.append(.entfernt(altZeilen[i]))
                i += 1
            } else if j < neuZeilen.count, eingefuegt.contains(j) {
                ergebnis.append(.neu(neuZeilen[j]))
                j += 1
            } else if i < altZeilen.count, j < neuZeilen.count {
                ergebnis.append(.gleich(altZeilen[i]))
                i += 1
                j += 1
            } else {
                // Kann bei einer gültigen Differenz nicht eintreten; schützt vor einer Endlosschleife.
                break
            }
        }
        return ergebnis
    }

    /// Kürzt lange Vergleiche: Unveränderte Zeilen weiter als `kontext` von einer
    /// Änderung entfernt werden zu einer Auslassung zusammengefasst.
    static func kompakt(_ zeilen: [OrdnerTextVergleichZeile], kontext: Int = 2) -> [OrdnerTextVergleichZeile] {
        let geaendert = zeilen.indices.filter { zeilen[$0].istGeaendert }
        guard !geaendert.isEmpty else { return zeilen }
        var behalten = Set<Int>()
        for index in geaendert {
            for k in max(0, index - kontext)...min(zeilen.count - 1, index + kontext) { behalten.insert(k) }
        }
        var ergebnis: [OrdnerTextVergleichZeile] = []
        var ausgelassen = 0
        for (index, zeile) in zeilen.enumerated() {
            if behalten.contains(index) {
                if ausgelassen > 0 { ergebnis.append(.auslassung(ausgelassen)) }
                ausgelassen = 0
                ergebnis.append(zeile)
            } else {
                ausgelassen += 1
            }
        }
        if ausgelassen > 0 { ergebnis.append(.auslassung(ausgelassen)) }
        return ergebnis
    }

    /// Ab so vielen Zeilen wird ein Textvergleich zunächst gekürzt gezeigt.
    static let textKompaktAb = 30

    /// Vergleich eines Texts für das Detail; lange Vergleiche gekürzt auf die
    /// Änderungen mit etwas Umfeld bzw. (bei ganz neuen Texten) auf den Anfang.
    static func textVergleich(_ aenderung: OrdnerTextAenderung, vollstaendig: Bool)
        -> (zeilen: [OrdnerTextVergleichZeile], istGekuerzt: Bool) {
        let alle = vergleiche(alt: aenderung.alt, neu: aenderung.neu)
        guard !vollstaendig, alle.count > textKompaktAb else { return (alle, false) }
        let kurz = kompakt(alle)
        if kurz.count <= textKompaktAb * 2, kurz.count < alle.count { return (kurz, true) }
        return (Array(alle.prefix(textKompaktAb)) + [.auslassung(alle.count - textKompaktAb)], true)
    }

    private static func zeilen(_ text: String) -> [String] {
        text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    // MARK: - Fortschritt und Stand

    /// Fortschritt als Satz.
    static func fortschritt(_ fortschritt: OrdnerFortschritt) -> String {
        switch fortschritt.abschnitt {
        case .bestand: "Bestand wird gelesen …"
        case .ordner: "Ordner wird gelesen und verglichen …"
        case .einlesen: "Objekte werden übernommen …"
        case .schreiben:
            fortschritt.gesamt > 0
                ? "Dateien abgleichen: \(fortschritt.erledigt) von \(fortschritt.gesamt)"
                : "Dateien werden abgeglichen …"
        }
    }

    /// Anteil (0…1) beim Schreiben; sonst `nil`.
    static func anteil(_ fortschritt: OrdnerFortschritt?) -> Double? {
        guard let fortschritt, fortschritt.abschnitt == .schreiben, fortschritt.gesamt > 0 else { return nil }
        return min(1, Double(fortschritt.erledigt) / Double(fortschritt.gesamt))
    }

    /// Stand als Satz für die Einstiegsansicht.
    static func stand(_ status: OrdnerStandStatus) -> String {
        switch status {
        case .keiner: "Kein gemerkter Stand — der nächste Abgleich vergleicht ohne Stand."
        case .geladen(let zeitpunkt): "Gemerkter Stand vom \(zeitpunkt.formatted(date: .abbreviated, time: .shortened))."
        case .unbrauchbar(let grund): "Gemerkter Stand unbrauchbar: \(grund)"
        }
    }
}
