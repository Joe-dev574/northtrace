// swift-tools-version: 6.2
// Core: the SwiftData models, their pure rules, and (later) the one owner of the
// ModelContainer. Shared by the Mac and iPhone/iPad apps. Phase 2.

import PackageDescription

let package = Package(
    name: "Core",

    // English is the source language for Core's String Catalog.
    defaultLocalization: "en",

    // Matches both app targets.
    platforms: [.macOS(.v26), .iOS(.v26)],

    products: [
        .library(name: "Core", targets: ["Core"]),
    ],

    // Core may use Design (logging, HexColor); Design must never use Core.
    dependencies: [
        .package(path: "../Design"),
    ],

    targets: [
        .target(
            name: "Core",
            dependencies: ["Design"],
            // The in-app help (Phase 10, file 110): one Markdown file per section, read by
            // `HelpLibrary` and shown by the apps; and the Welcome note's text (file 111).
            // Copied as folders so the files keep their names.
            resources: [.copy("Help"), .copy("Seeds")],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        // No app host: these tests can never open the real store.
        .testTarget(
            name: "CoreTests",
            dependencies: ["Core"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)
