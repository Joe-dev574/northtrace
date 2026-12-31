//
//  LaunchWork.swift
//  Core
//
//  Ported from Helix 1's "Helix Launch Coordinator.swift" (Phase 4, file 44; renamed, no
//  spaces in file names). Work that runs once per launch, not once per window, for both apps.
//  Changes from Helix:
//  - One place for both apps. NorthTrace had been running its housekeeping in every window's
//    `.task` (harmless, as each step is idempotent, but repeated with every window).
//  - It seeds the Default Constitution by its fixed id, so a new library has one, and on the
//    Mac the Welcome note (file 111, `WelcomeNote`) into a library with no notes yet.
//  - While the app stays open, the Trash is purged every hour with the same 7-day rule
//    (Helix ran a separate 24-hour timer, with its own cut-off; Gains #122).
//  - Dropped: the profile migration from Helix's single-profile days, the removed AI
//    feature's clean-up, Calendar (after the first release) and global hotkeys (likewise).
//    Reminders (Phase 6), metrics (Phase 10) and the connector (Phase 9) join here with their
//    features.
//

import Foundation
import OSLog
import Design
import SwiftData

@MainActor
public enum LaunchWork {

    private static var started = false
    private static var housekeeping: Task<Void, Never>?

    /// How often the Trash is purged while the app stays open.
    public static let housekeepingInterval: Duration = .seconds(60 * 60)

    /// Runs the launch work the first time it's called in this process; later calls (another
    /// window) do nothing. Returns `true` when it ran.
    ///
    /// - Parameters:
    ///   - keepTidying: purge the Trash every `housekeepingInterval` while the app runs. Off in
    ///     tests.
    ///   - welcomeNoteBy: the device adding the Welcome note to a new library, or `nil` not to
    ///     (the iPhone and iPad never add items; only the Mac passes itself).
    ///   - defaults: where this device remembers it added the Welcome note.
    @discardableResult
    public static func start(in context: ModelContext, keepTidying: Bool = true,
                             welcomeNoteBy device: DeviceIdentity? = nil,
                             defaults: UserDefaults = .standard) -> Bool {
        guard !started else { return false }
        started = true
        tidy(context, now: .now)
        do {
            try Constitution.ensureDefault(in: context)
            if let device { try WelcomeNote.seedIfNew(in: context, defaults: defaults, device: device) }
            try context.save()
        } catch {
            AppLog.persistence.error("Launch work couldn't save: \(error.localizedDescription)")
        }
        // Housekeeping isn't one of the person's own edits, so it isn't left on the undo history.
        context.undoManager?.removeAllActions()
        if keepTidying {
            housekeeping = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: housekeepingInterval)
                    guard !Task.isCancelled else { return }
                    TrashPurge.run(in: context)
                }
            }
        }
        return true
    }

    /// Merges copies sync couldn't prevent, then removes items past their 7 days in the Trash.
    static func tidy(_ context: ModelContext, now: Date) {
        let repaired = DuplicateRepair.run(in: context)
        let purged = TrashPurge.run(in: context, now: now)
        if repaired.total > 0 || purged.total > 0 {
            AppLog.persistence.info("Launch tidy: merged \(repaired.total) copies, purged \(purged.total) from the Trash")
        }
    }

    /// For tests: forget that the launch work ran.
    static func resetForTesting() {
        housekeeping?.cancel()
        housekeeping = nil
        started = false
    }
}
