//
//  CalendarSync+Events.swift
//  north_trace
//
//  Changing one event from the Calendar screen (Phase 10d; Helix's CalendarService update and
//  delete, and the reschedule in CalendarView). Changes from Helix:
//  - Events in calendars that can't be changed (subscriptions, holidays, shared read-only) are
//    refused here, and the screen doesn't offer to move or edit them; Helix let them be dragged
//    and the save failed silently.
//  - A failed save is reported back, so the screen can say so, and logged.
//  - Changing the event of a task the sync keeps (NorthTrace's calendar) is fine: the next pass
//    takes the new start as the task's due date.
//

import Core
import Design
import EventKit
import Foundation
import OSLog

extension CalendarSync {

    /// Whether `event` can be moved, edited or deleted.
    func canChange(_ event: EKEvent) -> Bool {
        event.calendar?.allowsContentModifications == true
    }

    /// Moves `event` to start at `start`, keeping its length. Returns `false` when it can't.
    @discardableResult
    func move(_ event: EKEvent, to start: Date) -> Bool {
        guard let oldStart = event.startDate, let oldEnd = event.endDate else { return false }
        return update(event, title: event.title ?? "", start: start, end: start.addingTimeInterval(oldEnd.timeIntervalSince(oldStart)))
    }

    /// Saves a new title and times for `event`. Returns `false` when it can't.
    @discardableResult
    func update(_ event: EKEvent, title: String, start: Date, end: Date) -> Bool {
        guard canChange(event), end >= start else { return false }
        event.title = title
        event.startDate = start
        event.endDate = end
        do {
            try store.save(event, span: .thisEvent, commit: true)
            return true
        } catch {
            AppLog.calendar.error("Saving an event failed: \(error.localizedDescription)")
            event.rollback()
            return false
        }
    }

    /// Deletes `event` (this occurrence only). Returns `false` when it can't.
    @discardableResult
    func delete(_ event: EKEvent) -> Bool {
        guard canChange(event) else { return false }
        do {
            try store.remove(event, span: .thisEvent, commit: true)
            return true
        } catch {
            AppLog.calendar.error("Deleting an event failed: \(error.localizedDescription)")
            return false
        }
    }
}

/// A new event as the New Event sheet fills it in.
struct NewEventDraft {
    var title = ""
    var location = ""
    var isAllDay = false
    var start = Date.now
    var end = Date.now.addingTimeInterval(3_600)
    /// The calendar it goes in; ignored when a task is linked (task events live in NorthTrace's).
    var calendarID: String?
    /// Seconds before the start for an alert (0 at the start); `nil` for none.
    var alertOffset: TimeInterval?
    var url = ""
    var notes = ""
}

extension CalendarSync {

    /// The calendars a new event can go in, by name.
    func writableCalendars() -> [EKCalendar] {
        store.calendars(for: .event)
            .filter(\.allowsContentModifications)
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    /// The calendar a new event goes in unless the person picks another.
    var defaultCalendarID: String? { store.defaultCalendarForNewEvents?.calendarIdentifier }

    /// Saves `draft` as a new event. With `task`, the event becomes that task's Calendar event:
    /// it goes in NorthTrace's calendar with the task's link, the task's due date moves to its
    /// start and Add to Calendar turns on, so the sync keeps the two in step from then on (Helix
    /// stored this Mac's local event id on the task). Returns `false` when it couldn't be saved.
    @discardableResult
    func createEvent(_ draft: NewEventDraft, linking task: UserTask? = nil) -> Bool {
        guard status == .on else { return false }
        let event = EKEvent(eventStore: store)
        event.title = task?.title ?? draft.title
        event.location = draft.location.isEmpty ? nil : draft.location
        event.isAllDay = draft.isAllDay
        event.startDate = draft.start
        event.endDate = max(draft.end, draft.start)
        event.notes = draft.notes.isEmpty ? nil : draft.notes
        if let task {
            event.calendar = northTraceCalendar()
            event.url = NavigationTarget.task(task.id).url
        } else {
            event.calendar = writableCalendars().first { $0.calendarIdentifier == draft.calendarID }
                ?? store.defaultCalendarForNewEvents
            event.url = URL(string: draft.url.trimmingCharacters(in: .whitespaces)).flatMap { $0.scheme == nil ? nil : $0 }
        }
        if let offset = draft.alertOffset {
            event.addAlarm(EKAlarm(relativeOffset: -offset))
        }
        guard event.calendar != nil else { return false }
        do {
            try store.save(event, span: .thisEvent, commit: true)
        } catch {
            AppLog.calendar.error("Saving a new event failed: \(error.localizedDescription)")
            return false
        }
        if let task {
            task.setDueDate(draft.start)
            task.setSendsToCalendar(true)
            task.markSynced(withEvent: Self.externalID(of: event))
        }
        return true
    }
}

extension EKEvent {
    /// A stable identity for lists: the event, its calendar and its start, so each day of a
    /// repeating event is its own item. Helix fell back to a fresh UUID for an event without an
    /// identifier, so the timeline redrew it as a new item every time.
    var listID: String {
        "\(calendarItemIdentifier)|\(calendar?.calendarIdentifier ?? "")|\(Int(startDate?.timeIntervalSince1970 ?? 0))"
    }
}
