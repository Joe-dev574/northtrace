//
//  CalendarSync+Pass.swift
//  north_trace
//
//  One sync pass (Phase 10d): read NorthTrace's calendar, ask `CalendarPlan` (Core) what to do,
//  and do it, in EventKit and on the tasks. Changes from Helix 1's CalendarService.swift:
//  - An event counts as deleted only when this Mac read it on an earlier pass and a direct
//    lookup no longer finds it (Helix cleared a task's link whenever its local id didn't
//    resolve, which on another Mac was always).
//  - Moving a task's due date moves its event and keeps the event's length; Helix reset every
//    event to one hour on each push.
//  - A sync isn't an edit: its changes are kept off the undo history.
//  - EventKit only searches four years at a time, so a pass covers the past year and the next
//    three; tasks due outside that wait for a later pass rather than being given a second event.
//

import Core
import Design
import EventKit
import Foundation
import OSLog
import SwiftData

extension CalendarSync {

    /// The span one pass reads: a year back, three ahead (EventKit's limit is four years).
    static func window(around now: Date, calendar: Calendar = .current) -> Range<Date>? {
        guard let start = calendar.date(byAdding: .year, value: -1, to: calendar.startOfDay(for: now)),
              let end = calendar.date(byAdding: .year, value: 3, to: start) else { return nil }
        return start..<end
    }

    func syncNow() {
        guard status == .on, let context, let calendar = northTraceCalendar(),
              let window = Self.window(around: .now) else { return }
        let predicate = store.predicateForEvents(withStart: window.lowerBound, end: window.upperBound, calendars: [calendar])
        let events = store.events(matching: predicate).map(Self.snapshot(of:))
        let linked = (try? context.fetch(FetchDescriptor<UserTask>(
            predicate: #Predicate { $0.sendsToCalendar || $0.calendarEventID != nil }))) ?? []
        // A task due outside the window has its event outside it too: leave it for later.
        let tasks = linked.filter { $0.dueDate.map(window.contains) ?? true }
        let seen = Set(UserDefaults.standard.stringArray(forKey: Self.seenKey) ?? [])
        let actions = CalendarPlan.actions(tasks: tasks.map(\.calendarState), events: events, seen: seen)
        UserDefaults.standard.set(events.map(\.externalID), forKey: Self.seenKey)
        guard !actions.isEmpty else { return }

        // A sync isn't the person's edit, so it stays off the undo history.
        context.undoManager?.disableUndoRegistration()
        defer { context.undoManager?.enableUndoRegistration() }
        let tasksByID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let eventsByID = Dictionary(events.map { ($0.externalID, $0) }, uniquingKeysWith: { first, _ in first })
        for action in actions {
            carryOut(action, tasks: tasksByID, events: eventsByID, calendar: calendar)
        }
        do {
            try context.save()
        } catch {
            AppLog.calendar.error("Saving the Calendar sync failed: \(error.localizedDescription)")
        }
        AppLog.calendar.info("Calendar sync: \(actions.count, privacy: .public) change(s)")
    }

    private func carryOut(_ action: CalendarPlan.Action, tasks: [UUID: UserTask],
                          events: [String: CalendarEventSnapshot], calendar: EKCalendar) {
        let now = Date.now
        switch action {
        case .create(let id):
            guard let task = tasks[id] else { return }
            let event = EKEvent(eventStore: store)
            event.calendar = calendar
            push(task, to: event, at: now)

        case .update(let id, let eventID, let pull, let push):
            guard let task = tasks[id], let snapshot = events[eventID],
                  let event = event(eventID, in: calendar) else { return }
            if pull { task.adoptCalendarStart(snapshot.start, at: now) }
            if push {
                self.push(task, to: event, at: now)
            } else {
                task.markSynced(withEvent: eventID, at: max(now, snapshot.lastModified ?? now))
            }

        case .remove(let eventID, let taskID):
            if let event = event(eventID, in: calendar) {
                do {
                    try store.remove(event, span: .thisEvent, commit: true)
                } catch {
                    AppLog.calendar.error("Removing an event failed: \(error.localizedDescription)")
                    return
                }
            }
            if let taskID, let task = tasks[taskID], task.calendarEventID == eventID { task.forgetCalendarEvent() }

        case .unlink(let id), .forget(let id):
            guard let task = tasks[id], let eventID = task.calendarEventID,
                  event(eventID, in: calendar) == nil else { return }
            if case .unlink = action { task.unlinkCalendarEvent(at: now) } else { task.forgetCalendarEvent() }
        }
    }

    /// Writes the task to its event (title, start, link), keeps the event's length, and records
    /// that they match.
    private func push(_ task: UserTask, to event: EKEvent, at now: Date) {
        guard let due = task.dueDate else { return }
        let length: TimeInterval = if let start = event.startDate, let end = event.endDate, end > start {
            end.timeIntervalSince(start)
        } else {
            3_600
        }
        event.title = task.title
        event.startDate = due
        event.endDate = due.addingTimeInterval(length)
        event.url = NavigationTarget.task(task.id).url
        do {
            try store.save(event, span: .thisEvent, commit: true)
        } catch {
            AppLog.calendar.error("Saving an event failed: \(error.localizedDescription)")
            return
        }
        task.markSynced(withEvent: Self.externalID(of: event), at: max(now, event.lastModifiedDate ?? now))
    }

    /// The event `externalID` in NorthTrace's calendar, looked up afresh.
    private func event(_ externalID: String, in calendar: EKCalendar) -> EKEvent? {
        let matches = store.calendarItems(withExternalIdentifier: externalID).compactMap { $0 as? EKEvent }
        if let match = matches.first(where: { $0.calendar?.calendarIdentifier == calendar.calendarIdentifier }) {
            return match
        }
        // An event without an external identifier goes by its local one (`externalID(of:)`).
        let local = store.calendarItem(withIdentifier: externalID) as? EKEvent
        return local?.calendar?.calendarIdentifier == calendar.calendarIdentifier ? local : nil
    }

    static func externalID(of event: EKEvent) -> String {
        let external: String? = event.calendarItemExternalIdentifier
        return external.flatMap { $0.isEmpty ? nil : $0 } ?? event.calendarItemIdentifier
    }

    private static func snapshot(of event: EKEvent) -> CalendarEventSnapshot {
        CalendarEventSnapshot(externalID: externalID(of: event), creationDate: event.creationDate,
                              lastModified: event.lastModifiedDate, title: event.title,
                              start: event.startDate ?? .distantPast, url: event.url)
    }
}
