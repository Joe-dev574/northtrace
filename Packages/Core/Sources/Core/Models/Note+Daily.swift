//
//  Note+Daily.swift
//  Core
//
//  Finding and making the day's daily note (Phase 7, file 87b), reworked from Helix 1's
//  Services/DailyNoteService.swift. A daily note is a Markdown note with a `dailyKey`
//  (`yyyy-MM-dd`), Mac only (decided 2026-11-09). Changes from Helix:
//  - Found by its `dailyKey`, never by its title: Helix compared the title with a formatted
//    date string and the dropped Update type, so renaming the note, or a different date format,
//    made it start a second one.
//  - Made with an id worked out from the day (`dailyID`), so two Macs opening today's note
//    before syncing make the same note, and DuplicateRepair merges the copies.
//  - Titled with the date in the person's own format ("Monday, November 23, 2026"); the key
//    stays `yyyy-MM-dd` whatever the format or language.
//  - Its first text is `DailySummary.markdown`, written once, through `edit(markdown:)`, so the
//    note has its words and edit stamp like any other. Opening it again leaves it alone.
//  - Not a singleton; one function each.
//

import Foundation
import SwiftData

extension Note {

    /// The id a day's daily note is made with: the same on every device.
    public nonisolated static func dailyID(forKey key: String) -> UUID {
        UUID.derived(from: "daily-note:\(key)")
    }

    /// The live daily note for `day`, if there is one. If two exist (one made before this rule,
    /// say), the oldest is used, then by id, so every device opens the same one.
    @MainActor
    public static func daily(for day: Date, calendar: Calendar = .current, in context: ModelContext) -> Note? {
        let key: String? = Note.dailyKey(for: day, calendar: calendar)
        let found = (try? context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.dailyKey == key }))) ?? []
        return found.filter { !$0.isInTrash }.min { lhs, rhs in
            lhs.createdAt != rhs.createdAt ? lhs.createdAt < rhs.createdAt : lhs.id.uuidString < rhs.id.uuidString
        }
    }

    /// The daily note for `day`, made with `summary()` when there isn't one yet. `isNew` says
    /// whether it was just made (so the caller can name the undo step and save).
    @MainActor
    public static func openDaily(for day: Date, summary: () -> DailySummary, by device: DeviceIdentity,
                                 calendar: Calendar = .current, context: ModelContext) -> (note: Note, isNew: Bool) {
        if let existing = daily(for: day, calendar: calendar, in: context) { return (existing, false) }
        let key = Note.dailyKey(for: day, calendar: calendar)
        var format = Date.FormatStyle.dateTime.weekday(.wide).month(.wide).day().year()
        format.calendar = calendar
        format.timeZone = calendar.timeZone
        let note = Note(title: day.formatted(format), type: .note)
        // The day's own id, unless a note already has it (today's, moved to the Trash): two
        // rows with one id would leave DuplicateRepair to choose between a fresh note and a
        // trashed one.
        let derived = dailyID(forKey: key)
        let taken = ((try? context.fetchCount(FetchDescriptor<Note>(predicate: #Predicate { $0.id == derived }))) ?? 0) > 0
        if !taken { note.id = derived }
        context.insert(note)
        note.makeDailyNote(for: day, calendar: calendar)
        let started = summary()
        note.edit(markdown: started.markdown, by: device)
        // Today's tasks are linked to the note: its inspector lists them, and "tasks found"
        // doesn't offer to make them again.
        let wanted = Set(started.forTodayIDs)
        let tasks = ((try? context.fetch(FetchDescriptor<UserTask>())) ?? []).filter { wanted.contains($0.id) }
        for task in tasks where !task.isInTrash { task.link(note) }
        return (note, true)
    }
}
