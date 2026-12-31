//
//  TodaySnapshot+Lists.swift
//  Core
//
//  The Today screen's lists and greeting (Phase 7, file 85), taken out of Helix 1's
//  TodayHubView.swift so they're tested. Changes from Helix:
//  - "Due Today" lists overdue tasks first, then today's, and the counts beside it are the
//    sidebar's (`TaskBadges.today` and `.overdue`), so a late task is counted once. Helix's
//    card held both but its "N due today" chip counted overdue tasks too, beside an "N overdue"
//    chip.
//  - Ties are broken by id, so the list doesn't reorder between redraws; dates are passed in.
//  - The greeting is a fact (`Greeting`), worded by the screen; Helix built "Good \(english)".
//

import Foundation

extension TodaySnapshot {

    /// Open, live tasks due before the end of today: overdue first, then by due date.
    public static func dueByToday(_ tasks: [UserTask], now: Date = .now, calendar: Calendar = .current) -> [UserTask] {
        guard let endOfToday = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return [] }
        return tasks
            .filter { task in
                guard !task.isInTrash, !task.isCompleted, let due = task.dueDate else { return false }
                return due < endOfToday
            }
            .sorted { lhs, rhs in
                let left = lhs.dueDate ?? .distantFuture, right = rhs.dueDate ?? .distantFuture
                return left != right ? left < right : lhs.id.uuidString < rhs.id.uuidString
            }
    }

    /// The notes to show: those written today if there are any, otherwise the most recently
    /// changed. `savedToday` says which, so the screen can title the card.
    public static func notesForToday(_ notes: [Note], limit: Int = 5, now: Date = .now,
                                     calendar: Calendar = .current) -> (savedToday: Bool, notes: [Note]) {
        let live = notes.filter { !$0.isInTrash }
        let today = live.filter { calendar.isDate($0.createdAt, inSameDayAs: now) }
        let chosen = today.isEmpty ? live : today
        let newestFirst = chosen.sorted { lhs, rhs in
            lhs.updatedAt != rhs.updatedAt ? lhs.updatedAt > rhs.updatedAt : lhs.id.uuidString < rhs.id.uuidString
        }
        return (!today.isEmpty, Array(newestFirst.prefix(limit)))
    }

    /// The part of the day the greeting names. Never "night": "good night" is a farewell, so
    /// someone up at 4:30 am is wished a good morning.
    public enum Greeting: Equatable, Sendable {
        case morning, afternoon, evening

        public init(hour: Int) {
            switch hour {
            case 0..<12: self = .morning
            case 12..<17: self = .afternoon
            default: self = .evening
            }
        }
    }
}
