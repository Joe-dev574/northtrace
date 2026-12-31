//
//  AppLog.swift
//  Design
//
//  Ported from Helix 1's HelixLog.swift (Phase 1, file 1).
//
//  One place for every `os.Logger` in NorthTrace:
//    1. App Store review: `print(_:)` goes to stderr; `os.Logger` writes to the
//       unified log with privacy-aware interpolation and per-category filtering.
//    2. Consistency: every logger shares one subsystem (the bundle id), so a single
//       Console.app filter (`subsystem == "com.tnt.northTrace"`) shows all of NorthTrace.
//
//  Call sites use the namespaced logger (`AppLog.sync.error(...)`), so category
//  strings live in exactly one place. Add a category when its phase starts.
//

import OSLog

/// App-wide logger namespace for the Mac and iPhone/iPad apps and every package.
///
/// `nonisolated` because the package defaults to the main actor, and code that runs
/// off it (sync, the connector, StoreKit updates) must still be able to log.
/// `Logger` is `Sendable`, so sharing these from any thread is safe.
public nonisolated enum AppLog {

    /// Matches the bundle id, so logs line up with the app in Console.app.
    public static let subsystem = "com.tnt.northTrace"

    // MARK: - App

    public static let app          = make("App")
    public static let navigation   = make("Navigation")

    // MARK: - Data

    public static let persistence  = make("Persistence")
    public static let sync         = make("Sync")
    public static let trash        = make("Trash")
    public static let importer     = make("Importer")

    // MARK: - Notes

    public static let noteEditor   = make("NoteEditor")
    public static let pictures     = make("Pictures")

    // MARK: - Integrations

    public static let reminders    = make("Reminders")
    public static let calendar     = make("Calendar")
    public static let connector    = make("Connector")
    public static let premium      = make("Premium")

    // MARK: - Dev module

    public static let dev          = make("Dev")

    // MARK: - Diagnostics

    public static let diagnostics  = make("Diagnostics")

    /// Every category name, in one list, so tests can check they stay unique.
    static let categories = [
        "App", "Navigation",
        "Persistence", "Sync", "Trash", "Importer",
        "NoteEditor", "Pictures",
        "Reminders", "Calendar", "Connector", "Premium",
        "Dev",
        "Diagnostics",
    ]

    private static func make(_ category: String) -> Logger {
        Logger(subsystem: subsystem, category: category)
    }
}
