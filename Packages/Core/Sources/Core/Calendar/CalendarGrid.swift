//
//  CalendarGrid.swift
//  Core
//
//  The date rules of Helix 1's Calendar screen (Views/Calendar/CalendarView.swift,
//  MonthGridView.swift and DayCell.swift; Phase 10d), out of the views so they're tested.
//  Changes from Helix:
//  - Events that overlap sit side by side (`EventColumns`); Helix drew them on top of each
//    other, so only the last one could be read or clicked.
//  - Tasks due on a day leave out completed ones and the Trash (Helix's day timeline showed
//    trashed tasks; only its month grid filtered them).
//  - Dragging snaps to 15 minutes, as Helix did, now as one tested rule.
//  - Week and month start on the person's first weekday, as Helix did.
//

import Foundation

public nonisolated enum CalendarGrid {

    /// The seven days of the week containing `date`, starting on the calendar's first weekday.
    public static func week(containing date: Date, calendar: Calendar = .current) -> [Date] {
        let day = calendar.startOfDay(for: date)
        let offset = (calendar.component(.weekday, from: day) - calendar.firstWeekday + 7) % 7
        guard let start = calendar.date(byAdding: .day, value: -offset, to: day) else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    /// The days of the month containing `date`, padded with `nil` so the first falls under its
    /// weekday and the grid is whole weeks.
    public static func month(containing date: Date, calendar: Calendar = .current) -> [Date?] {
        guard let start = calendar.date(from: calendar.dateComponents([.year, .month], from: date)),
              let days = calendar.range(of: .day, in: .month, for: start) else { return [] }
        let offset = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        var grid: [Date?] = Array(repeating: nil, count: offset)
        grid += days.map { calendar.date(byAdding: .day, value: $0 - 1, to: start) }
        while grid.count % 7 != 0 { grid.append(nil) }
        return grid
    }

    /// The span of the month containing `date`.
    public static func monthRange(containing date: Date, calendar: Calendar = .current) -> Range<Date>? {
        guard let start = calendar.date(from: calendar.dateComponents([.year, .month], from: date)),
              let end = calendar.date(byAdding: .month, value: 1, to: start) else { return nil }
        return start..<end
    }

    /// Very short weekday names in grid order (starting on the first weekday).
    public static func weekdaySymbols(calendar: Calendar = .current) -> [String] {
        let symbols = calendar.veryShortWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    /// Open tasks due on the day of `date`, earliest first; completed ones and the Trash are
    /// left out.
    public static func tasksDue(on date: Date, in tasks: [UserTask], calendar: Calendar = .current) -> [UserTask] {
        tasks.filter { task in
            guard !task.isCompleted, !task.isInTrash, let due = task.dueDate else { return false }
            return calendar.isDate(due, inSameDayAs: date)
        }
        .sorted { ($0.dueDate ?? .distantFuture, $0.id.uuidString) < ($1.dueDate ?? .distantFuture, $1.id.uuidString) }
    }

    /// Where a new event starts on `day`: the next whole hour when `day` is today, otherwise
    /// 9:00. Helix always used 9:00, which made a new event today start in the past.
    public static func defaultStart(on day: Date, now: Date = .now, calendar: Calendar = .current) -> Date {
        if calendar.isDate(day, inSameDayAs: now),
           let hour = calendar.dateInterval(of: .hour, for: now)?.end,
           calendar.isDate(hour, inSameDayAs: now) {
            return hour
        }
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? calendar.startOfDay(for: day)
    }

    /// Minutes since the start of the day of `date`.
    public static func minutesIntoDay(_ date: Date, calendar: Calendar = .current) -> Double {
        date.timeIntervalSince(calendar.startOfDay(for: date)) / 60
    }

    /// A drag of `points` on a timeline `hourHeight` points per hour, in minutes, snapped to
    /// the nearest quarter hour.
    public static func snappedMinutes(forDrag points: Double, hourHeight: Double) -> Double {
        guard hourHeight > 0 else { return 0 }
        return ((points / (hourHeight / 60)) / 15).rounded() * 15
    }
}

/// Side-by-side columns for overlapping events in a day timeline: each event gets a column
/// and the number of columns in its group of overlapping events.
public nonisolated enum EventColumns {

    public struct Placement: Equatable, Sendable {
        public let column: Int
        public let columns: Int
    }

    /// Placements for `spans` (start and end of each event, in the same order as given). An
    /// event takes the first free column; a group of events that overlap one another shares
    /// one column count.
    public static func place(_ spans: [Range<Date>]) -> [Placement] {
        let order = spans.indices.sorted { (spans[$0].lowerBound, spans[$0].upperBound) < (spans[$1].lowerBound, spans[$1].upperBound) }
        var columnOf = Array(repeating: 0, count: spans.count)
        var countOf = Array(repeating: 1, count: spans.count)
        var group: [Int] = []
        var groupEnd = Date.distantPast
        var columnEnds: [Date] = []

        func closeGroup() {
            let count = max(1, columnEnds.count)
            for index in group { countOf[index] = count }
            group = []
            columnEnds = []
        }

        for index in order {
            let span = spans[index]
            if span.lowerBound >= groupEnd { closeGroup() }
            if let free = columnEnds.firstIndex(where: { $0 <= span.lowerBound }) {
                columnOf[index] = free
                columnEnds[free] = span.upperBound
            } else {
                columnOf[index] = columnEnds.count
                columnEnds.append(span.upperBound)
            }
            group.append(index)
            groupEnd = max(groupEnd, span.upperBound)
        }
        closeGroup()
        return spans.indices.map { Placement(column: columnOf[$0], columns: countOf[$0]) }
    }
}
