//
//  UserTask+Calendar.swift
//  Core
//
//  A task's side of Calendar sync (Phase 10d): the "Add to Calendar" switch, what the sync
//  compares, and the change an event makes to its task. The Mac app's `CalendarSync` calls
//  these; nothing else changes the Calendar fields. Changes from Helix 1:
//  - "Add to Calendar" is a synced switch (`sendsToCalendar`), like "Send to Reminders". Helix
//    treated a stored `ekEventID` as the switch, so losing the id turned it off.
//  - Moving an event moves the task's due date through the task's own function; the link
//    records (`markSynced`, `forgetCalendarEvent`) aren't edits, so the task's edit date stays.
//

import Foundation

extension UserTask {

    /// Shows the task in Calendar, or stops (its event is then removed). Returns `true` when it
    /// changed.
    @discardableResult
    public func setSendsToCalendar(_ sends: Bool, at date: Date = .now) -> Bool {
        guard sends != sendsToCalendar else { return false }
        sendsToCalendar = sends
        touch(at: date)
        return true
    }

    /// What `CalendarPlan` needs to know about this task.
    public var calendarState: CalendarPlan.TaskState {
        CalendarPlan.TaskState(id: id, sendsToCalendar: sendsToCalendar, isInTrash: isInTrash, title: title,
                               dueDate: dueDate, eventID: calendarEventID, syncedAt: calendarSyncedAt,
                               updatedAt: updatedAt)
    }

    /// Takes on an event's new start as the due date.
    public func adoptCalendarStart(_ start: Date, at date: Date = .now) {
        setDueDate(start, at: date)
    }

    /// Records that the task matches the event `externalID` as of `date`. A sync record, not an
    /// edit, so the task's edit date doesn't move.
    public func markSynced(withEvent externalID: String, at date: Date = .now) {
        calendarEventID = externalID
        calendarSyncedAt = date
    }

    /// The task's event was deleted in Calendar: the task stays, and isn't added any more.
    public func unlinkCalendarEvent(at date: Date = .now) {
        forgetCalendarEvent()
        setSendsToCalendar(false, at: date)
    }

    /// Clears the link to an event that's gone or removed.
    public func forgetCalendarEvent() {
        calendarEventID = nil
        calendarSyncedAt = nil
    }
}
