//
//  OrdnerAbgleichKonfiguration.swift
//  OrdnerAbgleichCoreKit
//
//  Einstellbare Namen und Schwellen (E7).
//

import Foundation

/// Namen und Schwellen des Abgleichs einer App.
public nonisolated struct OrdnerAbgleichKonfiguration: Sendable, Equatable {

    /// Manifestdatei an der Wurzel mit `formatVersion`; `nil`: keine. Das Kit schreibt
    /// sie und prüft sie beim Lesen: Ist die Version im Ordner neuer als
    /// `formatVersion`, bricht der Abgleich ab (`formatVersionZuNeu`). Der Leser der App
    /// sieht sie nicht.
    public var manifest: String?
    /// Version des Ordnerformats der App.
    public var formatVersion: Int
    /// Papierkorb-Ordner an der Wurzel: Was die App im Ordner entfernt oder
    /// überschreibt, landet in `<papierkorb>/<JJJJ-MM-TT_HHMMSS>/<Pfad>`. Wird nie
    /// gelesen, gilt nie als überzählig, leeren darf ihn nur der Mensch.
    public var papierkorb: String
    /// Weitere Ordner an der Wurzel, die weder gelesen noch angefasst werden
    /// (`.git` und der Papierkorb immer).
    public var uebergangeneWurzelOrdner: Set<String>
    /// Nur diese Ordner an der Wurzel werden betreten (Dateien direkt an der Wurzel
    /// immer); `nil`: alle. Fremde Ordner (z. B. `notizen/` des Autors) bleiben so
    /// unberührt und werden nicht einmal gelesen.
    public var wurzelOrdner: Set<String>?
    /// Dateinamen, die überall übergangen werden.
    public var ignorierteDateinamen: Set<String>
    /// Ordner (relativ, mit `/` am Ende), die vollständig der App gehören: Was dort
    /// liegt und nicht zum Abbild gehört, wird beim Schreiben **endgültig** entfernt
    /// (z. B. mitgelieferte Pakete). Standard: keine.
    public var appVerwalteteOrdner: [String]
    /// Ab dieser Größe in Bytes bleibt ein Inhalt aus dem Ordner träge (Hash statt Bytes).
    public var grosseDateiAb: Int
    /// Ab so vielen „außen gelöscht“ — und mehr als der Hälfte des Stands — warnt der
    /// Plan, und „In der App löschen“ braucht eine ausdrückliche Bestätigung.
    public var mindestLoeschungen: Int
    /// Zusatzfelder der Manifestdatei, rein informativ (z. B. `app`, `schema`): Das Kit
    /// schreibt sie nach `formatVersion` in Schlüsselreihenfolge, liest sie nie zurück
    /// und nimmt sie in keine Signatur auf. Ein Schlüssel `formatVersion` wird
    /// übergangen. Standard: keine.
    public var manifestZusatz: [String: String]

    public init(
        manifest: String? = "ordner.yaml",
        formatVersion: Int = 1,
        papierkorb: String = ".papierkorb",
        uebergangeneWurzelOrdner: Set<String> = [],
        wurzelOrdner: Set<String>? = nil,
        ignorierteDateinamen: Set<String> = [".DS_Store"],
        appVerwalteteOrdner: [String] = [],
        grosseDateiAb: Int = 1 << 20,
        mindestLoeschungen: Int = 20,
        manifestZusatz: [String: String] = [:]
    ) {
        self.manifest = manifest
        self.formatVersion = formatVersion
        self.papierkorb = papierkorb
        self.uebergangeneWurzelOrdner = uebergangeneWurzelOrdner
        self.wurzelOrdner = wurzelOrdner
        self.ignorierteDateinamen = ignorierteDateinamen
        self.appVerwalteteOrdner = appVerwalteteOrdner
        self.grosseDateiAb = grosseDateiAb
        self.mindestLoeschungen = mindestLoeschungen
        self.manifestZusatz = manifestZusatz
    }

    /// Die Leseregeln daraus (`.git` und der Papierkorb sind immer übergangen).
    public var leseRegeln: OrdnerLeseRegeln {
        OrdnerLeseRegeln(
            uebergangeneWurzelOrdner: uebergangeneWurzelOrdner.union([".git", papierkorb]),
            wurzelOrdner: wurzelOrdner,
            ignorierteDateinamen: ignorierteDateinamen,
            grosseDateiAb: grosseDateiAb
        )
    }

    /// Zeile(n) für eine `.gitignore` des Ordners, die den Papierkorb ausnimmt. Die App
    /// kann sie in ihr Abbild aufnehmen.
    public var gitignoreZeilen: String { papierkorb + "/\n" }

    /// Unterordner des Papierkorbs für einen Lauf, z. B. `.papierkorb/2026-12-21_153012`.
    public func papierkorbLauf(_ zeitpunkt: Date) -> String {
        var kalender = Calendar(identifier: .gregorian)
        kalender.timeZone = .current
        let t = kalender.dateComponents([.year, .month, .day, .hour, .minute, .second], from: zeitpunkt)
        let name = String(format: "%04d-%02d-%02d_%02d%02d%02d",
                          t.year ?? 0, t.month ?? 0, t.day ?? 0, t.hour ?? 0, t.minute ?? 0, t.second ?? 0)
        return papierkorb + "/" + name
    }
}
