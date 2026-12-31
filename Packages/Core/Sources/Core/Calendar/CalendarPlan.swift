//
//  CalendarPlan.swift
//  Core
//
//  The sync rule of Helix 1's CalendarService.swift (Phase 10d), out of the service so it's
//  tested, built like `ReminderPlan`: given the tasks and the events that link to them, what
//  to do. The Mac app's `CalendarSync` reads the events, asks this, and carries the actions
//  out. Changes from Helix:
//  - An event is found by the task's link in its URL field (`northtrace://task/<id>`) and its
//    `calendarItemExternalIdentifier`, both the same on every Mac. Helix kept the local
//    `eventIdentifier` on the task; another Mac couldn't find that event, so Helix cleared the
//    link there and the task silently stopped showing in Calendar.
//  - One pass decides both directions: a difference goes the way of the side that changed
//    since the last match; when both changed, the later change wins; when neither did, a copy
//    from another Mac is still on its way, and nothing happens. Helix pushed from the task
//    screen and pulled on every Calendar change, so an older copy could win.
//  - The task's due date and title go to the event; the event's start comes back as the due
//    date (as Helix did). The event's other fields (end, location, notes) are the person's.
//  - An event deleted in Calendar turns the task's "Add to Calendar" off (the task stays), but
//    only once this Mac has seen that event itself: one made on another Mac and not arrived
//    here yet mustn't count as deleted. A task in the Trash, without a due date, or no longer
//    added has no event.
//  - Duplicates (two Macs both made the event) are repaired: every Mac keeps the oldest, then
//    by identifier, and removes the others. Helix had no guard.
//  - Ordinary events (no NorthTrace link) are never touched.
//

import Foundation

/// What NorthTrace knows about one event that links to a task, read from EventKit.
public nonisolated struct CalendarEventSnapshot: Equatable, Sendable {
    /// `calendarItemExternalIdentifier`: the same on every device.
    public let externalID: String
    public let creationDate: Date?
    public let lastModified: Date?
    public let title: String
    public let start: Date
    /// The task its URL links to.
    public let linkedTaskID: UUID?

    public init(externalID: String, creationDate: Date?, lastModified: Date?, title: String?, start: Date, url: URL?) {
        self.externalID = externalID
        self.creationDate = creationDate
        self.lastModified = lastModified
        self.title = title ?? ""
        self.start = start
        if let url, case .task(let id)? = NavigationTarget(url: url) {
            linkedTaskID = id
        } else {
            linkedTaskID = nil
        }
    }
}

public nonisolated enum CalendarPlan {

    /// What the sync needs to know about one task.
    public struct TaskState: Equatable, Sendable {
        public var id: UUID
        public var sendsToCalendar: Bool
        public var isInTrash: Bool
        public var title: String
        public var dueDate: Date?
        public var eventID: String?
        public var syncedAt: Date?
        public var updatedAt: Date

        public init(id: UUID, sendsToCalendar: Bool, isInTrash: Bool, title: String, dueDate: Date?,
                    eventID: String?, syncedAt: Date?, updatedAt: Date) {
            self.id = id
            self.sendsToCalendar = sendsToCalendar
            self.isInTrash = isInTrash
            self.title = title
            self.dueDate = dueDate
            self.eventID = eventID
            self.syncedAt = syncedAt
            self.updatedAt = updatedAt
        }

        /// In Calendar: added, has a due date, and not in the Trash.
        var belongsInCalendar: Bool { sendsToCalendar && !isInTrash && dueDate != nil }
    }

    public enum Action: Equatable, Sendable {
        /// Make an event for the task.
        case create(task: UUID)
        /// Link the task to `event`; take the event's start as the due date (`pull`), then write
        /// the task's title, due date and link to the event (`push`).
        case update(task: UUID, event: String, pull: Bool, push: Bool)
        /// Remove an event, and clear `task`'s link to it.
        case remove(event: String, task: UUID?)
        /// The task's event was deleted in Calendar: turn the task's "Add to Calendar" off.
        case unlink(task: UUID)
        /// The event of a task that isn't in Calendar is gone: clear the task's link to it.
        case forget(task: UUID)
    }

    /// The actions that bring `tasks` and `events` (every event that links to a task) in line.
    /// `seen` holds the events this Mac read on its last pass.
    public static func actions(tasks: [TaskState], events: [CalendarEventSnapshot], seen: Set<String>) -> [Action] {
        let tasksByID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var eventsByTask: [UUID: [CalendarEventSnapshot]] = [:]
        for event in events {
            // A link to a task this store doesn't have (yet) is left alone: it may be arriving.
            if let taskID = event.linkedTaskID, tasksByID[taskID] != nil {
                eventsByTask[taskID, default: []].append(event)
            }
        }

        var actions: [Action] = []
        for task in tasks {
            let found = (eventsByTask[task.id] ?? []).sorted(by: isKeptBefore)
            let eventIsGone = found.isEmpty && task.eventID.map(seen.contains) == true

            guard task.belongsInCalendar else {
                actions += found.map { .remove(event: $0.externalID, task: task.id) }
                if eventIsGone { actions.append(.forget(task: task.id)) }
                continue
            }
            guard let keeper = found.first else {
                if task.eventID == nil {
                    actions.append(.create(task: task.id))
                } else if eventIsGone {
                    actions.append(.unlink(task: task.id))
                }
                // Otherwise another Mac made the event and it hasn't arrived here yet.
                continue
            }
            actions += found.dropFirst().map { .remove(event: $0.externalID, task: nil) }
            if let update = update(task, with: keeper) { actions.append(update) }
        }
        return actions
    }

    /// Which of a task's events every Mac keeps: the oldest, then by identifier.
    static func isKeptBefore(_ lhs: CalendarEventSnapshot, _ rhs: CalendarEventSnapshot) -> Bool {
        let left = lhs.creationDate ?? .distantFuture, right = rhs.creationDate ?? .distantFuture
        return left != right ? left < right : lhs.externalID < rhs.externalID
    }

    /// Whether two moments are the same to the minute (EventKit drops seconds).
    static func sameMinute(_ lhs: Date, _ rhs: Date) -> Bool {
        (lhs.timeIntervalSinceReferenceDate / 60).rounded(.down) == (rhs.timeIntervalSinceReferenceDate / 60).rounded(.down)
    }

    /// How `task` and its event come back in line, or `nil` when they match.
    static func update(_ task: TaskState, with event: CalendarEventSnapshot) -> Action? {
        let relink = task.eventID != event.externalID || task.syncedAt == nil
        let dateDiffers = task.dueDate.map { !sameMinute($0, event.start) } ?? true
        let titleDiffers = task.title != event.title
        guard dateDiffers || titleDiffers else {
            return relink ? .update(task: task.id, event: event.externalID, pull: false, push: false) : nil
        }
        let lastMatch = task.syncedAt ?? .distantPast
        let eventChange = event.lastModified ?? .distantPast
        let taskChanged = task.updatedAt > lastMatch
        let eventChanged = eventChange > lastMatch
        let pull: Bool
        switch (taskChanged, eventChanged) {
        case (true, false): pull = false
        case (false, true): pull = dateDiffers
        case (true, true): pull = dateDiffers && eventChange > task.updatedAt
        case (false, false): return nil // the newer copy is still arriving from another Mac
        }
        // Only the start comes back; the title always goes from the task to the event.
        let push = !pull || titleDiffers
        return .update(task: task.id, event: event.externalID, pull: pull, push: push)
    }
}
