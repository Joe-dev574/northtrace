//
//  RemindersSync+Pass.swift
//  north_trace
//
//  One sync pass (Phase 6, file 77): read NorthTrace's list, ask `ReminderPlan` (Core) what to
//  do, and do it, in EventKit and on the tasks. Changes from Helix 1's RemindersSync.swift:
//  - Reminders are read into Sendable snapshots where EventKit hands them over, and written
//    back after looking each one up again on the main actor, so no `UncheckedSendable`
//    wrapper carries EventKit objects across (Helix's did).
//  - A reminder counts as deleted only when this Mac read it on an earlier pass and a direct
//    lookup no longer finds it, so a partial read can't unlink tasks (Helix did the lookup
//    only).
//  - A new reminder is written with the task's priority level only when it differs, and a
//    reminder without a time keeps it that way (`ReminderDue`).
//

import Core
import Design
import EventKit
import Foundation
import OSLog
import SwiftData

extension RemindersSync {

    func syncNow() async {
        guard status == .on, let context, let list = list() else { return }
        guard let reminders = await Self.read(list, in: store) else {
            AppLog.reminders.error("Reading the NorthTrace list failed; trying again later")
            return
        }
        let tasks = (try? context.fetch(FetchDescriptor<UserTask>(
            predicate: #Predicate { $0.sendsToReminders || $0.reminderID != nil }))) ?? []
        let seen = Set(UserDefaults.standard.stringArray(forKey: Self.seenKey) ?? [])
        let actions = ReminderPlan.actions(tasks: tasks.map(\.reminderState), reminders: reminders, seen: seen)
        UserDefaults.standard.set(reminders.map(\.externalID), forKey: Self.seenKey)
        guard !actions.isEmpty else { return }

        // A sync isn't the person's edit, so it stays off the undo history.
        context.undoManager?.disableUndoRegistration()
        defer { context.undoManager?.enableUndoRegistration() }
        let tasksByID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let remindersByID = Dictionary(reminders.map { ($0.externalID, $0) }, uniquingKeysWith: { first, _ in first })
        for action in actions {
            carryOut(action, tasks: tasksByID, reminders: remindersByID, list: list, context: context)
        }
        do {
            try context.save()
        } catch {
            AppLog.reminders.error("Saving the Reminders sync failed: \(error.localizedDescription)")
        }
        AppLog.reminders.info("Reminders sync: \(actions.count, privacy: .public) change(s)")
    }

    private func carryOut(_ action: ReminderPlan.Action, tasks: [UUID: UserTask], reminders: [String: ReminderSnapshot],
                          list: EKCalendar, context: ModelContext) {
        let now = Date.now
        switch action {
        case .create(let id):
            guard let task = tasks[id] else { return }
            let reminder = EKReminder(eventStore: store)
            reminder.calendar = list
            push(task, to: reminder, at: now)

        case .update(let id, let reminderID, let pull, let push):
            guard let task = tasks[id], let snapshot = reminders[reminderID],
                  let reminder = reminder(reminderID, in: list) else { return }
            if pull { task.adoptReminder(snapshot.fields, at: now) }
            if push {
                self.push(task, to: reminder, at: now)
            } else {
                task.markSynced(withReminder: reminderID, at: max(now, snapshot.lastModified ?? now))
            }

        case .importReminder(let reminderID):
            guard let snapshot = reminders[reminderID], let reminder = reminder(reminderID, in: list) else { return }
            let task = UserTask.makeFromReminder(snapshot, context: context, at: now)
            // At once, so the reminder carries the task's link (and its details) from now on.
            push(task, to: reminder, at: now)

        case .remove(let reminderID, let taskID):
            if let reminder = reminder(reminderID, in: list) {
                do {
                    try store.remove(reminder, commit: true)
                } catch {
                    AppLog.reminders.error("Removing a reminder failed: \(error.localizedDescription)")
                    return
                }
            }
            if let taskID, let task = tasks[taskID], task.reminderID == reminderID { task.forgetReminder() }

        case .unlink(let id), .forget(let id):
            guard let task = tasks[id], let reminderID = task.reminderID,
                  reminder(reminderID, in: list) == nil else { return }
            if case .unlink = action { task.unlinkReminder(at: now) } else { task.forgetReminder() }
        }
    }

    /// Writes the task to its reminder and records that they match.
    private func push(_ task: UserTask, to reminder: EKReminder, at now: Date) {
        reminder.title = task.title
        reminder.notes = ReminderNotes.text(details: task.details, taskID: task.id)
        reminder.dueDateComponents = ReminderDue.components(for: task.dueDate, current: reminder.dueDateComponents)
        reminder.isCompleted = task.isCompleted
        if ReminderPriority(eventKitValue: reminder.priority) != task.priority.reminderLevel {
            reminder.priority = task.priority.reminderLevel.eventKitValue
        }
        do {
            try store.save(reminder, commit: true)
        } catch {
            AppLog.reminders.error("Saving a reminder failed: \(error.localizedDescription)")
            return
        }
        task.markSynced(withReminder: Self.externalID(of: reminder), at: max(now, reminder.lastModifiedDate ?? now))
    }

    /// The reminder `externalID` in NorthTrace's list, looked up afresh.
    private func reminder(_ externalID: String, in list: EKCalendar) -> EKReminder? {
        let matches = store.calendarItems(withExternalIdentifier: externalID).compactMap { $0 as? EKReminder }
        if let match = matches.first(where: { $0.calendar?.calendarIdentifier == list.calendarIdentifier }) {
            return match
        }
        // A reminder without an external identifier goes by its local one (`externalID(of:)`).
        let local = store.calendarItem(withIdentifier: externalID) as? EKReminder
        return local?.calendar?.calendarIdentifier == list.calendarIdentifier ? local : nil
    }

    nonisolated static func externalID(of reminder: EKReminder) -> String {
        let external: String? = reminder.calendarItemExternalIdentifier
        return external.flatMap { $0.isEmpty ? nil : $0 } ?? reminder.calendarItemIdentifier
    }

    /// Every reminder in `list`, as snapshots made where EventKit hands them over.
    private nonisolated static func read(_ list: EKCalendar, in store: EKEventStore) async -> [ReminderSnapshot]? {
        let predicate = store.predicateForReminders(in: [list])
        return await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { reminders in
                continuation.resume(returning: reminders?.map(snapshot(of:)))
            }
        }
    }

    private nonisolated static func snapshot(of reminder: EKReminder) -> ReminderSnapshot {
        ReminderSnapshot(externalID: externalID(of: reminder), creationDate: reminder.creationDate,
                         lastModified: reminder.lastModifiedDate, title: reminder.title, notes: reminder.notes,
                         url: reminder.url, due: reminder.dueDateComponents, isCompleted: reminder.isCompleted,
                         priority: reminder.priority)
    }
}
