//
//  CalendarMonthGrid.swift
//  north_trace
//
//  Ported from Helix 1's Views/Calendar/MonthGridView.swift and the day tile in DayCell.swift
//  (Phase 10d): the month as whole weeks, each day with its first events and tasks due.
//  Clicking a day opens it in the day timeline. Changes from Helix:
//  - The grid's dates come from Core's tested `CalendarGrid.month`.
//  - Each day is a button with a spoken summary ("3 events, 1 task"); Helix's tiles were tap
//    gestures VoiceOver couldn't use.
//  - Today is marked in the theme's tint; Helix used a fixed red. Text uses the system's text
//    styles (Helix fixed 14, 10 and 9 points).
//  - Event colours are the person's calendar colours, as in Helix.
//

import Core
import Design
import EventKit
import SwiftUI

struct CalendarMonthGrid: View {
    let date: Date
    let events: [EKEvent]
    let tasks: [UserTask]
    let open: (Date) -> Void

    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue

    /// How many items a day shows before "+ n more".
    private let shownPerDay = 3

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        let calendar = Calendar.current
        let eventsByDay = Dictionary(grouping: events) { calendar.startOfDay(for: $0.startDate) }
        let tasksByDay = Dictionary(grouping: tasks.filter { !$0.isInTrash }) { calendar.startOfDay(for: $0.dueDate ?? .distantPast) }
        let days = CalendarGrid.month(containing: date)
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Array(CalendarGrid.weekdaySymbols().enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(theme.secondaryText)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, Spacing.sm)
            Divider()
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                ForEach(0..<(days.count / 7), id: \.self) { week in
                    GridRow {
                        ForEach(0..<7, id: \.self) { column in
                            if let day = days[week * 7 + column] {
                                let key = calendar.startOfDay(for: day)
                                MonthDayCell(day: day, events: eventsByDay[key] ?? [],
                                             tasks: tasksByDay[key] ?? [], shown: shownPerDay, theme: theme) {
                                    open(day)
                                }
                            } else {
                                Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                        }
                    }
                }
            }
        }
        .workspaceSurface(.canvas)
    }
}

/// One day of the month: its number, then its first events and tasks.
private struct MonthDayCell: View {
    let day: Date
    let events: [EKEvent]
    let tasks: [UserTask]
    let shown: Int
    let theme: WorkspaceTheme
    let open: () -> Void

    var body: some View {
        let isToday = Calendar.current.isDateInToday(day)
        let more = max(0, events.count + tasks.count - shown)
        Button(action: open) {
            VStack(alignment: .leading, spacing: 2) {
                Text(day.formatted(.dateTime.day()))
                    .font(.callout.weight(isToday ? .bold : .regular))
                    .foregroundStyle(isToday ? AnyShapeStyle(theme.tint) : AnyShapeStyle(theme.primaryText))
                    .padding(.horizontal, Spacing.xs)
                    .background(isToday ? theme.tint.opacity(0.15) : .clear, in: .capsule)
                ForEach(events.prefix(shown), id: \.listID) { event in
                    HStack(spacing: Spacing.xs) {
                        Circle()
                            .fill(Color(cgColor: event.calendar?.cgColor ?? CGColor(gray: 0.5, alpha: 1)))
                            .frame(width: 6, height: 6)
                        Text(event.title ?? "")
                            .lineLimit(1)
                    }
                    .font(.caption)
                }
                ForEach(tasks.prefix(max(0, shown - events.count))) { task in
                    Label(task.title.isEmpty ? String(localized: "Untitled Task") : task.title, systemImage: "circle")
                        .labelStyle(.titleAndIcon)
                        .font(.caption)
                        .lineLimit(1)
                        .foregroundStyle(theme.secondaryText)
                }
                if more > 0 {
                    Text("\(more) more")
                        .font(.caption2)
                        .foregroundStyle(theme.tertiaryText)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 76, maxHeight: .infinity, alignment: .topLeading)
            .padding(Spacing.xs)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .top) { Divider() }
        .accessibilityLabel(Text(day.formatted(date: .complete, time: .omitted)))
        .accessibilityValue(Text("\(events.count) events, \(tasks.count) tasks"))
        .help(day.formatted(date: .complete, time: .omitted))
    }
}
