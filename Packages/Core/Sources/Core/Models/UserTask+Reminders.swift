//
//  UserTask+Reminders.swift
//  Core
//
//  A task's side of Reminders sync (Phase 6, file 77): the toggle, what the sync compares, and
//  the changes a reminder makes to its task. The Mac app's `RemindersSync` calls these; nothing
//  here talks to EventKit. Changes from Helix 1:
//  - "Send to Reminders" is a synced field (`sendsToReminders`); Helix kept "local only" ids in
//    one Mac's UserDefaults, because adding a field to its store risked a migration failure.
//  - A reminder's changes go through the task's own functions, so completing a task in Reminders
//    sets its completion date (Helix set only `isCompleted`).
//  - A task made from a reminder keeps the reminder's link field in its details, as Helix did,
//    and gets an id derived from the reminder (`ReminderSnapshot.importedTaskID`).
//

import Foundation
import SwiftData

extension UserTask {

    /// Sends the task to Reminders, or stops (its reminder is then removed). Returns `true` when
    /// it changed.
    @discardableResult
    public func setSendsToReminders(_ sends: Bool, at date: Date = .now) -> Bool {
        guard sends != sendsToReminders else { return false }
        sendsToReminders = sends
        touch(at: date)
        return true
    }

    /// The fields a reminder shows for this task.
    public var reminderFields: ReminderFields {
        ReminderFields(title: title, details: details, dueDate: dueDate, isCompleted: isCompleted,
                       priority: priority.reminderLevel)
    }

    /// What `ReminderPlan` needs to know about this task.
    public var reminderState: ReminderPlan.TaskState {
        ReminderPlan.TaskState(id: id, sendsToReminders: sendsToReminders, isInTrash: isInTrash,
                               reminderID: reminderID, syncedAt: reminderSyncedAt, updatedAt: updatedAt,
                               fields: reminderFields)
    }

    /// Takes on a reminder's changes, then records that the two match.
    public func adoptReminder(_ fields: ReminderFields, at date: Date = .now) {
        rename(to: fields.title, at: date)
        setDetails(fields.details ?? "", at: date)
        setDueDate(fields.dueDate, at: date)
        if fields.isCompleted { complete(at: date) } else { reopen(at: date) }
        let newPriority = priority.adopting(fields.priority)
        if newPriority != priority {
            priority = newPriority
            touch(at: date)
        }
    }

    /// Records that the task matches the reminder `externalID` as of `date`. A sync record, not
    /// an edit, so the task's edit date doesn't move.
    public func markSynced(withReminder externalID: String, at date: Date = .now) {
        reminderID = externalID
        reminderSyncedAt = date
    }

    /// The task's reminder was deleted in Reminders: the task stays, and is no longer sent.
    public func unlinkReminder(at date: Date = .now) {
        forgetReminder()
        setSendsToReminders(false, at: date)
    }

    /// Clears the link to a reminder that's gone or removed.
    public func forgetReminder() {
        reminderID = nil
        reminderSyncedAt = nil
    }

    /// A new task from a reminder added to NorthTrace's list in Reminders, already linked to it.
    @MainActor
    @discardableResult
    public static func makeFromReminder(_ reminder: ReminderSnapshot, context: ModelContext,
                                        at date: Date = .now) -> UserTask {
        let fields = reminder.fields
        let task = UserTask(title: fields.title, dueDate: fields.dueDate,
                            priority: TaskPriority.defaultPriority.adopting(fields.priority))
        task.id = reminder.importedTaskID
        var details = fields.details ?? ""
        if let link = reminder.url?.absoluteString, !details.contains(link) {
            details = details.isEmpty ? link : "\(details)\n\n\(link)"
        }
        task.details = details.isEmpty ? nil : details
        task.createdAt = reminder.creationDate ?? date
        task.updatedAt = date
        task.sendsToReminders = true
        context.insert(task)
        task.markSynced(withReminder: reminder.externalID, at: date)
        return task
    }
}
