//
//  DailyNoteOpener.swift
//  north_trace
//
//  Phase 7, file 87b (reworked from Helix 1's DailyNoteService.swift and the Today hub's
//  Daily Log button): opening today's daily note from the Today screen or the command palette.
//  The rules are Core's (`Note.openDaily`, `DailySummary`). Mac only (decided 2026-11-09).
//  Changes from Helix:
//  - The summary's items are read only when the note is new, from the store's live items;
//    Helix's Today screen filtered six lists on every redraw to hand them over.
//  - Starting the note is one named undo step, saved before the window keeps its id.
//  - The note opens in the detail column beside what's on screen (the Today screen stays),
//    as Helix did.
//

import Core
import SwiftData
import SwiftUI

@MainActor
enum DailyNoteOpener {

    /// Opens today's daily note in the window, starting it if there isn't one yet.
    static func open(context: ModelContext, router: AppRouter, now: Date = .now) {
        func live<Record: PersistentModel & SyncedRecord>(_ type: Record.Type) -> [Record] {
            ((try? context.fetch(FetchDescriptor<Record>())) ?? []).filter { !$0.isInTrash }
        }
        let opened = UndoStep.perform(String(localized: "Start Today's Note"), undoManager: context.undoManager) {
            Note.openDaily(for: now, summary: {
                DailySummary(tasks: live(UserTask.self), plans: live(BuildPlan.self), issues: live(IssueLog.self),
                             devTasks: live(DevTask.self), decisions: live(Decision.self), now: now)
            }, by: .thisMac, context: context)
        }
        // Saved first, so a new note's identity is final before the window keeps it.
        if opened.isNew { try? context.save() }
        // Beside what's on screen, as in Helix: the Today screen stays in the middle column
        // (Joseph, 2026-11-23). `open` would move the window to Notes.
        router.show(.note(opened.note.id))
    }
}
