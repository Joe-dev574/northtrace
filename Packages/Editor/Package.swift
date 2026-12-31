// swift-tools-version: 6.2
// Editor: how a note's rich text is stored, and the views that edit it (Mac, TextKit 2) and
// read it (iPhone and iPad). Spike 0.5, then Phase 5. Shared by both apps.

import PackageDescription

let package = Package(
    name: "Editor",

    // English is the source language for Editor's String Catalog.
    defaultLocalization: "en",

    // Matches both app targets.
    platforms: [.macOS(.v26), .iOS(.v26)],

    products: [
        .library(name: "Editor", targets: ["Editor"]),
    ],

    // The stored format depends on Foundation only, so it reads the same on every device.
    // Editor may use Design for logging and text styles; Design and Core never use Editor.
    dependencies: [
        .package(path: "../Design"),
    ],

    targets: [
        .target(
            name: "Editor",
            dependencies: ["Design"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(
            name: "EditorTests",
            dependencies: ["Editor"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)
