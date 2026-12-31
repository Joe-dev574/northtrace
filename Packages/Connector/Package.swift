// swift-tools-version: 6.2
// ↑ Not a normal comment: it tells Xcode which package features this file may use.
//   6.2 is needed for .v26 and defaultIsolation, and it means Swift 6 language mode.

import PackageDescription

let package = Package(
    name: "Connector",

    // English is the source language for the String Catalog, once the connector has words to show.
    defaultLocalization: "en",

    // The connector runs on the Mac only (AGENTS: "Grok connector (Phase 9, Mac only)"), but
    // its rules are plain Swift, so the package builds for both, like the others.
    platforms: [.macOS(.v26), .iOS(.v26)],

    // What the package offers to the outside world: one library the Mac app imports.
    products: [
        .library(name: "Connector", targets: ["Connector"]),
    ],

    // Design for `AppLog` (the connector's log category); Core for the models the tools read
    // and change (files 102–103); Editor for rich-text note bodies (`NoteBodyCodec`, file 103).
    dependencies: [
        .package(path: "../Design"),
        .package(path: "../Core"),
        .package(path: "../Editor"),
    ],

    targets: [
        // The code in Sources/Connector: the wire protocol (file 99) first; the server and its
        // tools join in Phase 9. Default MainActor, like the apps.
        .target(
            name: "Connector",
            dependencies: ["Design", "Core", "Editor"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        // The tests in Tests/ConnectorTests. They never open a port or the real store.
        .testTarget(
            name: "ConnectorTests",
            dependencies: ["Connector", "Core", "Editor"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)
