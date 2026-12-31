//
//  UserTask+Actions.swift
//  Core
//
//  The actions on a task's row and right-click menu (Phase 6, file 75), taken out of Helix 1's
//  TaskRowView.swift so they're tested and set both sides of every link. Changes from Helix:
//  - Add to Today makes the task due today at the end of the working day (5 pm, or the end of
//    the day once that's passed). Helix set it to the start of today, midnight, which had
//    already passed, so the task showed as overdue the moment it was added to Today.
//  - Flag and Duplicate go through the model, which touches the task. Helix toggled
//    `isFlagged` and copied the tag list directly, so neither side was told and the edit date
//    didn't move.
//  - Create Note writes the note through `Note.edit` (its words stored, its edit stamped) and
//    links it both ways; Helix set `content` directly and appended the note to one side.
//

import Foundation
import SwiftData

extension UserTask {

    public func setFlagged(_ flagged: Bool, at date: Date = .now) {
        guard flagged != isFlagged else { return }
        isFlagged = flagged
        touch(at: date)
    }

    /// Makes the task due today: at the end of the working day (`DueDateParser.defaultHour`),
    /// or at the end of today once that time has passed, so it's never overdue on arrival.
    public func scheduleForToday(now: Date = .now, calendar: Calendar = .current) {
        dueDate = UserTask.dueToday(now: now, calendar: calendar)
        touch(at: now)
    }

    /// "Today, still ahead": the end of the working day, or the end of today once that's
    /// passed. Add to Today and a new task in Upcoming use it.
    public nonisolated static func dueToday(now: Date = .now, calendar: Calendar = .current) -> Date {
        let workdayEnd = calendar.date(bySettingHour: DueDateParser.defaultHour, minute: 0, second: 0, of: now) ?? now
        let dayEnd = calendar.date(bySettingHour: 23, minute: 59, second: 0, of: now) ?? now
        return workdayEnd > now ? workdayEnd : dayEnd
    }

    /// A copy of the task: open, with its details, due date, priority, flag, folder, project,
    /// tags and linked notes, titled as a copy and placed just after it.
    @discardableResult
    public func duplicate(at date: Date = .now) -> UserTask {
        let copy = UserTask(title: String(localized: "\(title) copy", bundle: .module,
                                          comment: "Title of a duplicated task. The argument is the original title."),
                            dueDate: dueDate, priority: priority)
        modelContext?.insert(copy)
        copy.details = details
        copy.isFlagged = isFlagged
        copy.sortIndex = sortIndex + 1
        copy.file(in: folder)
        copy.assign(to: project)
        for tag in tags ?? [] where !tag.isInTrash { copy.addTag(tag) }
        for note in linkedNotes ?? [] where !note.isInTrash { copy.link(note) }
        copy.touch(at: date)
        return copy
    }

    /// A new note from the task: titled like it, holding its details, in its project, and
    /// linked to it both ways.
    @discardableResult
    public func makeNote(by device: DeviceIdentity, at date: Date = .now) -> Note {
        let note = Note(title: title)
        modelContext?.insert(note)
        let words = details ?? ""
        // Text that isn't a rich-text envelope reads as plain text in the editor.
        note.edit(content: words, plainText: words, by: device, at: date)
        note.assign(to: project)
        link(note)
        return note
    }
}
