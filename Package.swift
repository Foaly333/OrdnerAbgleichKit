// swift-tools-version: 6.4
//
//  OrdnerAbgleichKit — Abgleich eines App-Bestands mit einem frei gewählten Ordner.
//
//  Eine App spiegelt einen Teilbestand als Dateibaum in einen Ordner, ein externer
//  Autor (Mensch oder KI) liest und ändert ihn, die App gleicht per Knopf mit
//  Vorschau ab — in beide Richtungen, mit Dreiwegevergleich über einen Stand.
//
//  Produkte:
//  - OrdnerAbgleichCoreKit: Zugriff (Bookmark), Ablage (Dateisystem und Speicher),
//    YAML-Hülle, Namen, Kanon und Signaturen, Stand, Einordnung, Entscheidungen,
//    Hinausschreiben mit Papierkorb, Andockstelle und Engine — ohne SwiftUI.
//  - OrdnerAbgleichViewKit: Vorschau-UI.
//
//  Die App liefert ihre Fachlogik über die Andockstelle `OrdnerAbgleichDomaene`.
//  Bezeichner sind deutsch, wie in KIKit und im Bestand der Apps.
//

import PackageDescription

/// Gleiche Concurrency-Einstellungen wie in den konsumierenden App-Projekten:
/// Default Actor Isolation = MainActor + Approachable Concurrency.
let appIsolationSettings: [SwiftSetting] = [
    .defaultIsolation(MainActor.self),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
]

let package = Package(
    name: "OrdnerAbgleichKit",
    defaultLocalization: "de",
    platforms: [
        .iOS(.v27),
        .macOS(.v27),
    ],
    products: [
        .library(name: "OrdnerAbgleichCoreKit", targets: ["OrdnerAbgleichCoreKit"]),
        .library(name: "OrdnerAbgleichViewKit", targets: ["OrdnerAbgleichViewKit"]),
    ],
    dependencies: [
        // Dieselbe Version wie im MaterialOrganizer (6.2.2, „Up to Next Major“).
        .package(url: "https://github.com/jpsim/Yams.git", from: "6.2.2"),
    ],
    targets: [
        .target(
            name: "OrdnerAbgleichCoreKit",
            dependencies: [.product(name: "Yams", package: "Yams")],
            path: "Sources/OrdnerAbgleichCoreKit",
            swiftSettings: appIsolationSettings
        ),
        .target(
            name: "OrdnerAbgleichViewKit",
            dependencies: ["OrdnerAbgleichCoreKit"],
            path: "Sources/OrdnerAbgleichViewKit",
            swiftSettings: appIsolationSettings
        ),
        // Testdomäne (Mappen, Notizen, Schlagworte) für die Tests beider Produkte;
        // kein Produkt, eine App sieht sie nie.
        .target(
            name: "OrdnerAbgleichTestHilfen",
            dependencies: ["OrdnerAbgleichCoreKit"],
            path: "Tests/OrdnerAbgleichTestHilfen",
            swiftSettings: appIsolationSettings
        ),
        .testTarget(
            name: "OrdnerAbgleichCoreKitTests",
            dependencies: ["OrdnerAbgleichCoreKit", "OrdnerAbgleichTestHilfen", .product(name: "Yams", package: "Yams")],
            path: "Tests/OrdnerAbgleichCoreKitTests",
            swiftSettings: appIsolationSettings
        ),
        .testTarget(
            name: "OrdnerAbgleichViewKitTests",
            dependencies: ["OrdnerAbgleichViewKit", "OrdnerAbgleichCoreKit", "OrdnerAbgleichTestHilfen"],
            path: "Tests/OrdnerAbgleichViewKitTests",
            swiftSettings: appIsolationSettings
        ),
    ]
)
