//
//  ReminderPlan.swift
//  Core
//
//  The sync rule of Helix 1's RemindersSync.swift (Phase 6, file 77), out of the service so
//  it's tested: given the tasks and the reminders in NorthTrace's list, what to do. The Mac
//  app's `RemindersSync` reads the list, asks this, and carries the actions out. Changes from
//  Helix:
//  - One pass decides both directions. Helix pulled on every Reminders change and pushed from
//    each screen that edited a task, so a field could be overwritten by an older copy.
//    Here a difference goes the way of the side that changed since the last match; when
//    both changed, the later change wins; when neither did, a copy from another Mac is still
//    on its way, and nothing happens until it arrives.
//  - Only tasks the person sends to Reminders have reminders (decision 9B6D0BA6); Helix
//    pushed every task and kept the opt-outs in one Mac's settings.
//  - A reminder deleted in Reminders unlinks its task, which stays (its toggle turns off). Helix
//    moved the task to the Trash. Either way only once this Mac has seen the reminder itself:
//    a reminder made on another Mac and not yet arrived here mustn't count as deleted.
//  - Duplicates are repaired: when two Macs both made a reminder for one task, every Mac keeps
//    the same one (oldest, then by identifier) and removes the others. Helix had no guard.
//  - A task in the Trash has no reminder; restoring it makes a new one.
//

import Foundation

public nonisolated enum ReminderPlan {

    /// What the sync needs to know about one task.
    public struct TaskState: Equatable, Sendable {
        public var id: UUID
        public var sendsToReminders: Bool
        public var isInTrash: Bool
        public var reminderID: String?
        public var syncedAt: Date?
        public var updatedAt: Date
        public var fields: ReminderFields

        public init(id: UUID, sendsToReminders: Bool, isInTrash: Bool, reminderID: String?,
                    syncedAt: Date?, updatedAt: Date, fields: ReminderFields) {
            self.id = id
            self.sendsToReminders = sendsToReminders
            self.isInTrash = isInTrash
            self.reminderID = reminderID
            self.syncedAt = syncedAt
            self.updatedAt = updatedAt
            self.fields = fields
        }
    }

    public enum Action: Equatable, Sendable {
        /// Make a reminder for the task.
        case create(task: UUID)
        /// Link the task to `reminder`; copy the reminder's fields to the task (`pull`), then the
        /// task's fields and link to the reminder (`push`).
        case update(task: UUID, reminder: String, pull: Bool, push: Bool)
        /// Make a task from a reminder added to the list in Reminders.
        case importReminder(String)
        /// Remove a reminder, and clear `task`'s link to it.
        case remove(reminder: String, task: UUID?)
        /// The task's reminder was deleted in Reminders: stop sending the task.
        case unlink(task: UUID)
        /// The reminder of a task that isn't sent is gone: clear the task's link to it.
        case forget(task: UUID)
    }

    /// The actions that bring `tasks` and `reminders` (every reminder in NorthTrace's list) in
    /// line. `seen` holds the reminders this Mac read on its last pass.
    public static func actions(tasks: [TaskState], reminders: [ReminderSnapshot], seen: Set<String>) -> [Action] {
        let tasksByID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let tasksByReminder = Dictionary(tasks.compactMap { task in task.reminderID.map { ($0, task) } },
                                         uniquingKeysWith: { first, _ in first })
        var remindersByTask: [UUID: [ReminderSnapshot]] = [:]
        var actions: [Action] = []

        for reminder in reminders {
            if let taskID = reminder.linkedTaskID {
                // A link to a task this store doesn't have (yet): it may still be arriving from
                // another Mac, so the reminder is left alone rather than imported again.
                if tasksByID[taskID] != nil { remindersByTask[taskID, default: []].append(reminder) }
            } else if let task = tasksByReminder[reminder.externalID] {
                remindersByTask[task.id, default: []].append(reminder)
            } else if !reminder.fields.isCompleted {
                actions.append(.importReminder(reminder.externalID))
            }
        }

        for task in tasks {
            let found = (remindersByTask[task.id] ?? []).sorted(by: isKeptBefore)
            let isSent = task.sendsToReminders && !task.isInTrash
            let reminderIsGone = found.isEmpty && task.reminderID.map(seen.contains) == true

            guard isSent else {
                actions += found.map { .remove(reminder: $0.externalID, task: task.id) }
                if reminderIsGone { actions.append(.forget(task: task.id)) }
                continue
            }
            guard let keeper = found.first else {
                if task.reminderID == nil {
                    actions.append(.create(task: task.id))
                } else if reminderIsGone {
                    actions.append(.unlink(task: task.id))
                }
                // Otherwise another Mac made the reminder and it hasn't arrived here yet.
                continue
            }
            actions += found.dropFirst().map { .remove(reminder: $0.externalID, task: nil) }
            if let update = update(task, with: keeper) { actions.append(update) }
        }
        return actions
    }

    /// Which of a task's reminders every Mac keeps: the oldest, then by identifier.
    static func isKeptBefore(_ lhs: ReminderSnapshot, _ rhs: ReminderSnapshot) -> Bool {
        let left = lhs.creationDate ?? .distantFuture, right = rhs.creationDate ?? .distantFuture
        return left != right ? left < right : lhs.externalID < rhs.externalID
    }

    /// How `task` and its reminder come back in line, or `nil` when they match.
    static func update(_ task: TaskState, with reminder: ReminderSnapshot) -> Action? {
        let linkMissing = reminder.linkedTaskID != task.id
        let relink = linkMissing || task.reminderID != reminder.externalID || task.syncedAt == nil
        guard reminder.fields != task.fields else {
            return relink ? .update(task: task.id, reminder: reminder.externalID, pull: false, push: linkMissing) : nil
        }
        let lastMatch = task.syncedAt ?? .distantPast
        let reminderChange = reminder.lastModified ?? .distantPast
        let taskChanged = task.updatedAt > lastMatch
        let reminderChanged = reminderChange > lastMatch
        let pull: Bool
        switch (taskChanged, reminderChanged) {
        case (true, false): pull = false
        case (false, true): pull = true
        case (true, true): pull = reminderChange > task.updatedAt
        case (false, false): return nil // the newer copy is still arriving from another Mac
        }
        // After a pull the reminder only needs writing when its link is missing.
        return .update(task: task.id, reminder: reminder.externalID, pull: pull, push: !pull || linkMissing)
    }
}
