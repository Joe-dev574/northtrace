//
//  WelcomeNote.swift
//  Core
//
//  The Welcome to NorthTrace note (Phase 10, file 111), split from Helix 1's
//  Services/SpotlightIndexingRoot.swift. A new library on a Mac starts with one ordinary
//  Markdown note that says where to begin; its text is `Seeds/Welcome.md`, bundled with Core.
//  Changes from Helix:
//  - A seed row with a fixed id, so copies made on two Macs merge (`DuplicateRepair`), found
//    by that id, never by its title.
//  - Written once and never rewritten. Helix found the note by its title ("Welcome to Helix")
//    and replaced its text whenever the template's version went up, so the person's edits
//    were lost, a note they'd given that title was overwritten, and a deleted one came back.
//  - Only a new library gets it: never one that already holds a note (live or in the Trash),
//    and never twice on one Mac. Helix seeded every device on its first launch.
//  Dropped: Helix's Inbox, Work and Personal folders and its sample task ("Review today's
//  notes"). Nothing in NorthTrace needs an Inbox, and sample items are clutter to clear away.
//  Spotlight indexing, the other half of that file, waits for after the first release.
//

import Design
import Foundation
import OSLog
import SwiftData

public nonisolated enum WelcomeNote {
    /// The Welcome note's id, the same on every device. Written as bytes because
    /// `UUID(uuidString:)` is optional (no force unwrap).
    public static let id = UUID(uuid: (
        0x4E, 0x54, 0x57, 0x45, 0x4C, 0x43, 0x40, 0x01,
        0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01
    ))

    /// Set once this Mac has offered a Welcome note (per device, never synced).
    public static let seededKey = "welcomeNote.seeded"

    /// The note's text, or `nil` if the bundled file is missing (which tests catch).
    public static var text: String? {
        guard let url = Bundle.module.resourceURL?.appending(path: "Seeds/Welcome.md") else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    /// Whether to add the Welcome note: only to a library with no notes at all, and only if
    /// this device hasn't added one before.
    public static func shouldSeed(seededBefore: Bool, noteCount: Int) -> Bool {
        !seededBefore && noteCount == 0
    }

    /// Adds the Welcome note to a new library. Returns it, or `nil` when the rule says no.
    /// Marks the device as seeded either way, so a library that started empty and then filled
    /// up from iCloud isn't offered one later.
    @MainActor
    @discardableResult
    public static func seedIfNew(in context: ModelContext, defaults: UserDefaults = .standard,
                                 device: DeviceIdentity) throws -> Note? {
        let seededBefore = defaults.bool(forKey: seededKey)
        defaults.set(true, forKey: seededKey)
        guard shouldSeed(seededBefore: seededBefore, noteCount: try context.fetchCount(FetchDescriptor<Note>())),
              let text else { return nil }
        let note = Note(title: String(localized: "Welcome to NorthTrace", bundle: .module), type: .note)
        note.id = id
        context.insert(note)
        note.edit(markdown: text, by: device)
        AppLog.persistence.info("Added the Welcome note to a new library")
        return note
    }
}
