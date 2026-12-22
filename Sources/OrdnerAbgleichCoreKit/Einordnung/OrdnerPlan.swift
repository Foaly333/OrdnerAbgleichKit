//
//  OrdnerPlan.swift
//  OrdnerAbgleichCoreKit
//
//  Plan- und Zeilentypen: Einordnung je Objekt aus App (A), Ordner (O) und Stand (S),
//  wie die Vorschau sie zeigt und das Anwenden sie umsetzt.
//

import Foundation

// MARK: - Einordnung

/// Warum ein Objekt hinausgeschrieben wird.
public nonisolated enum OrdnerHinausArt: String, Sendable, Equatable {
    /// Nur in der App (neu seit dem Stand bzw. ohne Stand).
    case neu
    /// In der App geändert.
    case geaendert
    /// Inhalt gleich, aber der Pfad im Ordner weicht vom Pfad der App ab (außen
    /// umbenannt): Die App schreibt an ihren Pfad, die alten Dateien wandern dorthin.
    case umbenennen
    /// App und Ordner gleich dem Stand, aber außen fehlt eine Datei, die die App für das
    /// Objekt geschrieben hat (z. B. ein geteiltes Bild): Die App schreibt sie wieder
    /// hinaus (`OrdnerPlanZeile.wiederherzustellen`, Referenz R14).
    case wiederherstellen
}

/// Wie ein Objekt hereinkommt.
public nonisolated enum OrdnerHereinArt: String, Sendable, Equatable {
    /// Nur im Ordner.
    case neu
    /// Im Ordner geändert, Lage gleich.
    case geaendert
    /// Unter ein anderes Elternobjekt verschoben, Inhalt gleich.
    case verschoben
    case verschobenUndGeaendert
}

/// Einordnung eines Objekts.
public nonisolated enum OrdnerEinordnung: Sendable, Equatable {
    case unveraendert
    case hinaus(OrdnerHinausArt)
    case herein(OrdnerHereinArt)
    /// Beide Seiten seit dem Stand verschieden geändert (bzw. ohne Stand verschieden).
    case konflikt
    /// Im Ordner gelöscht, der Stand kennt es. `appGeaendert`: zugleich in der App geändert.
    case aussenGeloescht(appGeaendert: Bool)
    /// In der App gelöscht, der Stand kennt es. `ordnerGeaendert`: zugleich im Ordner geändert.
    case inAppGeloescht(ordnerGeaendert: Bool)
    /// Im Ordner (oder im Abbild) abgelehnt; gilt nie als gelöscht.
    case abgelehnt(grund: String)
    /// Außen nur geändert, was die App nicht zurückliest (Lesehilfen, Darstellung);
    /// die App schreibt ihre Fassung zurück.
    case nichtUebernommen

    /// Kurzname für Diagnose und Tests, z. B. `herein.geaendert`.
    public var name: String {
        switch self {
        case .unveraendert: "unveraendert"
        case .hinaus(let art): "hinaus." + art.rawValue
        case .herein(let art): "herein." + art.rawValue
        case .konflikt: "konflikt"
        case .aussenGeloescht(let geaendert): geaendert ? "aussenGeloescht.appGeaendert" : "aussenGeloescht"
        case .inAppGeloescht(let geaendert): geaendert ? "inAppGeloescht.ordnerGeaendert" : "inAppGeloescht"
        case .abgelehnt: "abgelehnt"
        case .nichtUebernommen: "nichtUebernommen"
        }
    }
}

// MARK: - Differenz

/// Ein geändertes Feld.
public nonisolated struct OrdnerFeldAenderung: Sendable, Equatable {
    public var feld: String
    public var alt: String?
    public var neu: String?
    public init(feld: String, alt: String?, neu: String?) {
        self.feld = feld
        self.alt = alt
        self.neu = neu
    }
}

/// Ein geänderter Text mit beiden Fassungen; `nil` heißt: gibt es auf dieser Seite nicht.
public nonisolated struct OrdnerTextAenderung: Sendable, Equatable {
    public var bezeichnung: String
    public var alt: String?
    public var neu: String?
    public init(bezeichnung: String, alt: String?, neu: String?) {
        self.bezeichnung = bezeichnung
        self.alt = alt
        self.neu = neu
    }
}

/// Entfernte und neue Einträge einer geordneten Liste.
public nonisolated struct OrdnerListenAenderung: Sendable, Equatable {
    public var liste: String
    public var entfernt: [String]
    public var hinzu: [String]
    /// Die gemeinsamen Einträge stehen in anderer Reihenfolge.
    public var reihenfolgeGeaendert: Bool

    public init(liste: String, entfernt: [String] = [], hinzu: [String] = [], reihenfolgeGeaendert: Bool = false) {
        self.liste = liste
        self.entfernt = entfernt
        self.hinzu = hinzu
        self.reihenfolgeGeaendert = reihenfolgeGeaendert
    }

    public var istLeer: Bool { entfernt.isEmpty && hinzu.isEmpty && !reihenfolgeGeaendert }
}

/// Differenz zweier Fassungen eines Objekts für die Vorschau: „alt“ ist die Fassung der
/// App, „neu“ die des Ordners. Nur zur Anzeige.
public nonisolated struct OrdnerDifferenz: Sendable, Equatable {
    public var felder: [OrdnerFeldAenderung]
    public var texte: [OrdnerTextAenderung]
    public var listen: [OrdnerListenAenderung]

    public init(felder: [OrdnerFeldAenderung] = [], texte: [OrdnerTextAenderung] = [], listen: [OrdnerListenAenderung] = []) {
        self.felder = felder
        self.texte = texte
        self.listen = listen
    }

    public var istLeer: Bool { felder.isEmpty && texte.isEmpty && listen.isEmpty }
}

// MARK: - Zeile

/// Ein Objekt der App, das ein anderes verwendet (für „wird aus n … entfernt“).
public nonisolated struct OrdnerVerwendung: Sendable, Hashable {
    /// Das verwendende Objekt.
    public var objekt: OrdnerKennung
    /// Seine Art.
    public var art: OrdnerArt
    /// Wie oft es das Ziel nennt.
    public var anzahl: Int

    public init(objekt: OrdnerKennung, art: OrdnerArt, anzahl: Int) {
        self.objekt = objekt
        self.art = art
        self.anzahl = anzahl
    }
}

/// Eine Zeile des Plans: ein Objekt.
public nonisolated struct OrdnerPlanZeile: Sendable, Equatable, Identifiable {
    public var id: OrdnerKennung { kennung }
    public var kennung: OrdnerKennung
    public var art: OrdnerArt
    public var titel: String
    public var einordnung: OrdnerEinordnung
    /// Pfad der Hauptdatei im Abbild der App.
    public var appPfad: String?
    /// Pfad der Hauptdatei im Ordner.
    public var ordnerPfad: String?
    /// Pfad laut Stand.
    public var standPfad: String?
    /// Die Datei im Ordner trägt keine Kennung; die App vergibt sie beim Einlesen.
    public var ohneKennung: Bool
    /// Bei „hinaus“: Im Ordner hat sich zugleich Nichtgelesenes geändert, das das
    /// Hinausschreiben überschreibt.
    public var ueberschreibtAussen: Bool
    /// Bei „herein“ und „Konflikt“: alt = App, neu = Ordner.
    public var differenz: OrdnerDifferenz?
    /// Bei „außen gelöscht“: Objekte der App, die dieses verwenden.
    public var verwendetIn: [OrdnerVerwendung]
    /// Bei „außen gelöscht“: Objekte der App, deren Elternobjekt dieses ist.
    public var inhalte: [OrdnerKennung]
    /// Bei „Konflikt“, „außen gelöscht“ und „in der App gelöscht“: Die Vorprüfung der App
    /// (`OrdnerAbgleichDomaene.pruefeVorab`) sperrt die Entscheidung, die den Bestand
    /// ändern würde (`OrdnerEntscheidung.gesperrte(fuer:)`); hier steht ihr Grund.
    public var sperrGrund: String?
    /// Bei „abgelehnt“: Folge-Ablehnung — die Zeile hängt nur an diesen abgelehnten
    /// Objekten (Verweis, Lage). Leer bei einer ursächlichen Ablehnung (Referenz R14).
    public var folgeVon: [OrdnerKennung]
    /// Bei Zeilen, die eingelesen werden können („herein“, Konflikt, in der App gelöscht):
    /// Objekte, ohne die die Zeile beim Anwenden nicht übernommen werden kann (Referenz
    /// R17). Ob sie es bei den aktuell gewählten Entscheidungen wird, sagt
    /// `OrdnerAbgleichPlan.nichtUebernommen(auswahl:entscheidungen:)`.
    public var haengtAn: [OrdnerAbhaengigkeit]
    /// Bei `hinaus(.wiederherstellen)` (und einem zugleich in der App geänderten Objekt):
    /// Dateien, die außen fehlen und die die App wieder hinausschreibt (Referenz R14).
    public var wiederherzustellen: [String]

    public init(kennung: OrdnerKennung, art: OrdnerArt, titel: String, einordnung: OrdnerEinordnung,
                appPfad: String? = nil, ordnerPfad: String? = nil, standPfad: String? = nil,
                ohneKennung: Bool = false, ueberschreibtAussen: Bool = false, differenz: OrdnerDifferenz? = nil,
                verwendetIn: [OrdnerVerwendung] = [], inhalte: [OrdnerKennung] = [], sperrGrund: String? = nil,
                folgeVon: [OrdnerKennung] = [], haengtAn: [OrdnerAbhaengigkeit] = [], wiederherzustellen: [String] = []) {
        self.haengtAn = haengtAn
        self.wiederherzustellen = wiederherzustellen
        self.kennung = kennung
        self.art = art
        self.titel = titel
        self.einordnung = einordnung
        self.appPfad = appPfad
        self.ordnerPfad = ordnerPfad
        self.standPfad = standPfad
        self.ohneKennung = ohneKennung
        self.ueberschreibtAussen = ueberschreibtAussen
        self.differenz = differenz
        self.verwendetIn = verwendetIn
        self.inhalte = inhalte
        self.sperrGrund = sperrGrund
        self.folgeVon = folgeVon
    }

    /// Abgelehnt nur als Folge anderer Ablehnungen (`folgeVon` nicht leer).
    public var istFolgeAblehnung: Bool {
        if case .abgelehnt = einordnung { !folgeVon.isEmpty } else { false }
    }

    /// Nur „herein“ hat einen Haken und lässt sich in der Vorschau abwählen; Konflikte
    /// und Löschungen brauchen eine Entscheidung (`OrdnerEntscheidung`).
    public var istWaehlbar: Bool {
        if case .herein = einordnung { true } else { false }
    }

    /// Bleibt beim Anwenden ohne Entscheidung unangetastet, auch im Ordner: Konflikt,
    /// Löschung, Abgelehntes. Nicht ausgewählte „herein“-Zeilen kommen hinzu.
    public var istGeschuetzt: Bool {
        switch einordnung {
        case .konflikt, .aussenGeloescht, .inAppGeloescht, .abgelehnt: true
        case .unveraendert, .hinaus, .herein, .nichtUebernommen: false
        }
    }
}

// MARK: - Plan

/// Zustand des Abgleichsstands für die Anzeige.
public nonisolated enum OrdnerStandStatus: Sendable, Equatable {
    case keiner
    case geladen(zeitpunkt: Date)
    case unbrauchbar(grund: String)
}

/// Ergebnis „Abgleich planen“ — was die Vorschau zeigt.
public nonisolated struct OrdnerAbgleichPlan: Sendable, Equatable {
    /// Je Kennung eine Zeile, nach Rang der Art, Titel, Kennung sortiert.
    public var zeilen: [OrdnerPlanZeile] = []
    public var stand: OrdnerStandStatus = .keiner
    /// Dateien im Ordner ohne Objekt (sortiert).
    public var nichtZugeordnet: [String] = []
    public var hinweise: [String] = []
    /// Der Ordner war leer, der Stand kannte Objekte: Der Stand von diesem Zeitpunkt
    /// wurde verworfen, gerechnet ist ohne Stand (Neubeginn).
    public var standVerworfen: Date?
    /// Deutliche Warnung, wenn ein großer Teil der Objekte im Ordner fehlt.
    public var loeschWarnung: String?
    /// Darstellung der Arten, die im Plan vorkommen.
    public var arten: [OrdnerArt: OrdnerArtDarstellung] = [:]

    public init(zeilen: [OrdnerPlanZeile] = [], stand: OrdnerStandStatus = .keiner, nichtZugeordnet: [String] = [],
                hinweise: [String] = [], standVerworfen: Date? = nil, loeschWarnung: String? = nil,
                arten: [OrdnerArt: OrdnerArtDarstellung] = [:]) {
        self.zeilen = zeilen
        self.stand = stand
        self.nichtZugeordnet = nichtZugeordnet
        self.hinweise = hinweise
        self.standVerworfen = standVerworfen
        self.loeschWarnung = loeschWarnung
        self.arten = arten
    }

    /// Darstellung einer Art (Rückfall: `OrdnerArtDarstellung.unbekannt`).
    public func darstellung(_ art: OrdnerArt) -> OrdnerArtDarstellung {
        arten[art] ?? (art == .datei ? .datei : .unbekannt(art))
    }

    public func gefiltert(_ einordnung: (OrdnerEinordnung) -> Bool) -> [OrdnerPlanZeile] {
        zeilen.filter { einordnung($0.einordnung) }
    }

    /// Objekte des Bestands im Plan (ohne Dateien ohne Objekt).
    public var anzahlBestandsobjekte: Int { zeilen.filter { darstellung($0.art).istBestandsobjekt }.count }

    public var alleUnveraendert: Bool {
        zeilen.allSatisfy { $0.einordnung == .unveraendert }
    }

    /// Kennungen aller „herein“-Zeilen — die Vorauswahl der Vorschau.
    public var standardAuswahl: Set<OrdnerKennung> {
        Set(zeilen.filter(\.istWaehlbar).map(\.kennung))
    }

    public func zeile(_ kennung: OrdnerKennung) -> OrdnerPlanZeile? {
        zeilen.first { $0.kennung == kennung }
    }
}

// MARK: - Unangetastet

/// Warum ein Objekt beim Hinausschreiben unangetastet blieb.
public nonisolated enum OrdnerUnangetastetGrund: String, Sendable, CaseIterable, Comparable {
    case konflikt
    case aussenGeloescht
    case inAppGeloescht
    case abgelehnt
    /// „herein“, aber nicht eingelesen (nicht ausgewählt bzw. „In Ordner schreiben“).
    case nichtEingelesen

    public init?(_ einordnung: OrdnerEinordnung) {
        switch einordnung {
        case .konflikt: self = .konflikt
        case .aussenGeloescht: self = .aussenGeloescht
        case .inAppGeloescht: self = .inAppGeloescht
        case .abgelehnt: self = .abgelehnt
        case .herein: self = .nichtEingelesen
        case .unveraendert, .hinaus, .nichtUebernommen: return nil
        }
    }

    public var bezeichnung: String {
        switch self {
        case .konflikt: "Konflikt"
        case .aussenGeloescht: "Außen gelöscht"
        case .inAppGeloescht: "In der App gelöscht"
        case .abgelehnt: "Abgelehnt"
        case .nichtEingelesen: "Im Ordner geändert, nicht eingelesen"
        }
    }

    private var rang: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rang < rhs.rang }
}
