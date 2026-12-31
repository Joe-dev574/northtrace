//
//  UserTask.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 15). Changes from Helix:
//  - Priority is a `TaskPriority` (stored as its number) with one default, Low. Helix's model
//    defaulted to High while its screens defaulted to Low.
//  - The colour for a priority left the model (it imported SwiftUI and was written twice);
//    it belongs to the task views in Phase 6.
//  - No `isJunkDrawer`: Capture becomes its own model. The importer turns Helix's Capture
//    tasks into Capture items.
//  - No `ekEventID` (Calendar sync comes after the first release). The Reminders fields stay.
//  - One Trash (the shared `deletedAt`); trashing no longer clears the flag.
//  - `complete(at:)` / `reopen()` own `completedAt` (Helix's screens set it by hand).
//  - Overdue / upcoming take the date and calendar, so they're testable and never force-unwrap.
//  - The text field `notes` is now `details`, so it can't be confused with linked notes.
//  - `project` arrived with Project (file 16); set through `assign(to:)`.
//

import Foundation
import SwiftData

/// A task, with an optional due date, priority, tags, folder and linked notes, and an optional
/// link to an Apple Reminders item (Mac only).
@Model
public nonisolated final class UserTask: SyncedRecord {
    public var id: UUID = UUID()
    public var title: String = ""
    /// Free-text details shown under the title.
    public var details: String?
    public var dueDate: Date?
    /// The stored `TaskPriority` number. Use `priority`; this exists so lists can sort by it.
    public private(set) var priorityRawValue: Int = TaskPriority.defaultPriority.rawValue
    public var isFlagged: Bool = false
    public private(set) var isCompleted: Bool = false
    /// When the task was completed; `nil` while it's open.
    public private(set) var completedAt: Date?
    /// Position in a manually ordered list.
    public var sortIndex: Int = 0
    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now
    public var deletedAt: Date?

    // MARK: Reminders (Mac only; off until the switch from Helix 1)

    /// Whether the person chose to send this task to Apple Reminders ("Send to Reminders").
    /// Stored on the task, so every Mac agrees (Helix kept its opt-outs in one Mac's settings).
    public internal(set) var sendsToReminders: Bool = false
    /// The linked reminder's `calendarItemExternalIdentifier`, the EventKit identifier that's
    /// the same on every device (the local one can change in a full sync).
    public internal(set) var reminderID: String?
    /// When this task and its reminder last matched.
    public internal(set) var reminderSyncedAt: Date?

    // MARK: Calendar (Mac only; off until it's turned on, Phase 10d)

    /// Whether the person chose to show this task in Apple Calendar ("Add to Calendar"). Stored
    /// on the task, so every Mac agrees.
    public internal(set) var sendsToCalendar: Bool = false
    /// The linked event's `calendarItemExternalIdentifier`, the same on every device. Helix kept
    /// the local `eventIdentifier` (`ekEventID`), which another Mac couldn't find, so its sync
    /// quietly unlinked the task there.
    public internal(set) var calendarEventID: String?
    /// When this task and its event last matched.
    public internal(set) var calendarSyncedAt: Date?

    // MARK: Relationships

    /// The folder the task is filed in. Purging the folder leaves the task unfiled.
    public private(set) var folder: Folder?
    /// The project the task belongs to. Purging the project leaves the task without one.
    public private(set) var project: Project?
    @Relationship(inverse: \Tag.tasks)
    public private(set) var tags: [Tag]? = []
    @Relationship(inverse: \Note.linkedTasks)
    public private(set) var linkedNotes: [Note]? = []
    /// The Build Plan task this was promoted from, if any. Set through `DevTask.promote(to:)`.
    public internal(set) var promotedFrom: DevTask?

    public init(title: String, dueDate: Date? = nil, priority: TaskPriority = .defaultPriority) {
        self.title = title
        self.dueDate = dueDate
        self.priorityRawValue = priority.rawValue
    }

    public var priority: TaskPriority {
        get { TaskPriority(storedValue: priorityRawValue) }
        set {
            priorityRawValue = newValue.rawValue
            touch()
        }
    }

    // MARK: - Completion

    public func complete(at date: Date = .now) {
        guard !isCompleted else { return }
        isCompleted = true
        completedAt = date
        touch(at: date)
    }

    public func reopen(at date: Date = .now) {
        guard isCompleted else { return }
        isCompleted = false
        completedAt = nil
        touch(at: date)
    }

    // MARK: - Due dates

    /// `true` when the task is open and its due date has passed.
    public func isOverdue(now: Date = .now) -> Bool {
        guard let dueDate, !isCompleted else { return false }
        return dueDate < now
    }

    /// `true` when the task is open and due in the next 7 days: from now until the end of the
    /// sixth day after today. The one Upcoming rule for the sidebar badge, the Upcoming list and
    /// project counts (decision: Upcoming = the next 7 days, 2026-11-18).
    public func isUpcoming(now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard let dueDate, !isCompleted,
              let end = calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: now))
        else { return false }
        return dueDate >= now && dueDate < end
    }

    // MARK: - Relationships (both sides, one place)

    public func file(in newFolder: Folder?) {
        folder?.tasks?.removeAll { $0 === self }
        folder = newFolder
        if let newFolder, !(newFolder.tasks ?? []).contains(where: { $0 === self }) {
            newFolder.tasks.append(self)
        }
        touch()
    }

    /// Moves the task into `newProject`, or out of any project with `nil`.
    public func assign(to newProject: Project?) {
        project?.tasks?.removeAll { $0 === self }
        project = newProject
        if let newProject, !(newProject.tasks ?? []).contains(where: { $0 === self }) {
            newProject.tasks.append(self)
        }
        touch()
    }

    public func addTag(_ tag: Tag) {
        guard !(tags ?? []).contains(where: { $0 === tag }) else { return }
        tags.append(tag)
        if !(tag.tasks ?? []).contains(where: { $0 === self }) {
            tag.tasks.append(self)
        }
        touch()
    }

    public func removeTag(_ tag: Tag) {
        tags?.removeAll { $0 === tag }
        tag.tasks?.removeAll { $0 === self }
        touch()
    }

    public func link(_ note: Note) {
        guard !(linkedNotes ?? []).contains(where: { $0 === note }) else { return }
        linkedNotes.append(note)
        if !(note.linkedTasks ?? []).contains(where: { $0 === self }) {
            note.linkedTasks.append(self)
        }
        touch()
    }

    public func unlink(_ note: Note) {
        linkedNotes?.removeAll { $0 === note }
        note.linkedTasks?.removeAll { $0 === self }
        touch()
    }
}
