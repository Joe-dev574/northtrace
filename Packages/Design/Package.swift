// swift-tools-version: 6.2
// ↑ Not a normal comment: it tells Xcode which package features this file may use.
//   6.2 is needed for .v26 and defaultIsolation, and it means Swift 6 language mode.

import PackageDescription

let package = Package(
    name: "Design",

    // English is the source language for the String Catalog (Sources/Design/Localizable.xcstrings).
    defaultLocalization: "en",

    // The oldest OS this code runs on. It matches both app targets.
    platforms: [.macOS(.v26), .iOS(.v26)],

    // What the package offers to the outside world: one library the apps can import.
    products: [
        .library(name: "Design", targets: ["Design"]),
    ],

    targets: [
        // The code in Sources/Design. Default MainActor, like the apps.
        .target(
            name: "Design",
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        // The tests in Tests/DesignTests. They run with no app, so they never touch the real store.
        //   Same MainActor default as the code, or tests can't read MainActor values.
        .testTarget(
            name: "DesignTests",
            dependencies: ["Design"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)
