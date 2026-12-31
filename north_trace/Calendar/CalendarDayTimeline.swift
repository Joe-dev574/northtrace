//
//  CalendarDayTimeline.swift
//  north_trace
//
//  Ported from the day view of Helix 1's Views/Calendar/CalendarView.swift and its
//  CalendarEventBlock and WeekDayButton (Phase 10d): a week strip, the day's all-day events,
//  and a 24-hour timeline of events (left) beside the tasks due (right), with a line at the
//  current time. Changes from Helix:
//  - All-day events have their own strip; Helix drew them at midnight.
//  - Overlapping events sit side by side (Core's `EventColumns`); Helix stacked them.
//  - Events in calendars that can't be changed can't be dragged or opened for editing.
//  - Hour labels use the Mac's own time format; Helix built "9 AM" from English.
//  - Today is the theme's tint and the current-time line the danger colour; text uses the
//    system's text styles (Helix fixed 15 points and red).
//  - Dragging honours Reduce Motion (no scale or shadow).
//

import Core
import Design
import EventKit
import SwiftUI

struct CalendarDayTimeline: View {
    @Binding var date: Date
    let events: [EKEvent]
    let tasks: [UserTask]
    let edit: (EKEvent) -> Void

    @Environment(AppRouter.self) private var router
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @ScaledMetric(relativeTo: .body) private var hourHeight: CGFloat = 64
    @State private var width: CGFloat = 600

    private let labelWidth: CGFloat = 56

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        let timed = events.filter { !$0.isAllDay }
        let allDay = events.filter(\.isAllDay)
        let due = CalendarGrid.tasksDue(on: date, in: tasks)
        VStack(spacing: 0) {
            weekStrip(theme: theme)
            Divider()
            if !allDay.isEmpty {
                allDayStrip(allDay)
                Divider()
            }
            ScrollViewReader { proxy in
                ScrollView {
                    timeline(timed: timed, due: due, theme: theme)
                        .padding(.horizontal, Spacing.sm)
                }
                .onAppear { proxy.scrollTo(max(0, Calendar.current.component(.hour, from: .now) - 2), anchor: .top) }
            }
        }
        .workspaceSurface(.canvas)
    }

    // MARK: - Week strip

    private func weekStrip(theme: WorkspaceTheme) -> some View {
        HStack(spacing: 0) {
            ForEach(CalendarGrid.week(containing: date), id: \.self) { day in
                let isToday = Calendar.current.isDateInToday(day)
                let isShown = Calendar.current.isDate(day, inSameDayAs: date)
                Button { date = day } label: {
                    VStack(spacing: 2) {
                        Text(day.formatted(.dateTime.weekday(.narrow)))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(isToday ? AnyShapeStyle(theme.tint) : AnyShapeStyle(theme.secondaryText))
                        Text(day.formatted(.dateTime.day()))
                            .font(.body.weight(isToday || isShown ? .semibold : .regular))
                            .foregroundStyle(isShown && isToday ? AnyShapeStyle(Color(nsColor: .alternateSelectedControlTextColor))
                                             : isToday ? AnyShapeStyle(theme.tint) : AnyShapeStyle(theme.primaryText))
                            .frame(minWidth: 28, minHeight: 28)
                            .background {
                                if isShown { Circle().fill(isToday ? theme.tint : theme.tint.opacity(0.18)) }
                            }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Spacing.xs)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(day.formatted(date: .complete, time: .omitted)))
                .accessibilityAddTraits(isShown ? .isSelected : [])
            }
        }
        .padding(.horizontal, Spacing.sm)
        .background(.bar)
    }

    private func allDayStrip(_ allDay: [EKEvent]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            ForEach(allDay, id: \.listID) { event in
                Button { edit(event) } label: {
                    Text(event.title ?? "")
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Spacing.sm)
                        .padding(.vertical, 2)
                        .background(event.color.opacity(0.18), in: .rect(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .disabled(!(event.calendar?.allowsContentModifications ?? false))
            }
        }
        .padding(.leading, labelWidth)
        .padding(Spacing.sm)
    }

    // MARK: - Timeline

    private func timeline(timed: [EKEvent], due: [UserTask], theme: WorkspaceTheme) -> some View {
        let placements = EventColumns.place(timed.map { $0.startDate..<max($0.endDate, $0.startDate.addingTimeInterval(1_800)) })
        let lanes = max(120, width - labelWidth)
        let eventLane = lanes * (due.isEmpty ? 1 : 0.7)
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(0..<24, id: \.self) { hour in
                    HStack(alignment: .top, spacing: 0) {
                        Text(Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: date)?
                            .formatted(.dateTime.hour()) ?? "")
                            .font(.caption2)
                            .foregroundStyle(theme.secondaryText)
                            .frame(width: labelWidth - Spacing.sm, alignment: .trailing)
                            .padding(.trailing, Spacing.sm)
                            .offset(y: -6)
                        VStack(spacing: 0) { Divider(); Spacer(minLength: 0) }
                    }
                    .frame(height: hourHeight)
                    .id(hour)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { if abs(width - $0) > 0.5 { width = $0 } }

            ForEach(Array(timed.enumerated()), id: \.element.listID) { index, event in
                let placement = placements[index]
                let columnWidth = eventLane / CGFloat(placement.columns)
                TimelineEventBlock(event: event, hourHeight: hourHeight, edit: edit)
                    .frame(width: max(40, columnWidth - 2))
                    .padding(.leading, labelWidth + CGFloat(placement.column) * columnWidth)
            }

            ForEach(due) { task in
                let minutes = task.dueDate.map { CalendarGrid.minutesIntoDay($0) } ?? 0
                Button { router.show(.task(task.id)) } label: {
                    Label(task.title.isEmpty ? String(localized: "Untitled Task") : task.title, systemImage: "circle")
                        .font(.caption)
                        .lineLimit(1)
                        .padding(.horizontal, Spacing.xs)
                        .padding(.vertical, 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(theme.tint.opacity(0.12), in: .rect(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .frame(width: max(60, lanes * 0.3 - Spacing.sm))
                .padding(.leading, labelWidth + eventLane + Spacing.xs)
                .offset(y: minutes * hourHeight / 60)
                .accessibilityHint(Text("Opens the task"))
            }

            if Calendar.current.isDateInToday(date) {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    let offset = CalendarGrid.minutesIntoDay(context.date) * hourHeight / 60
                    HStack(spacing: 0) {
                        Circle().fill(Color.danger).frame(width: 8, height: 8)
                        Rectangle().fill(Color.danger).frame(height: 1.5)
                    }
                    .padding(.leading, labelWidth - 4)
                    .offset(y: offset - 4)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
        }
    }
}

/// One timed event: its calendar's colour, title and time; dragged to move (snapped to the
/// quarter hour), clicked to edit, when its calendar allows changes.
private struct TimelineEventBlock: View {
    let event: EKEvent
    let hourHeight: CGFloat
    let edit: (EKEvent) -> Void

    @Environment(CalendarSync.self) private var calendarSync
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragMinutes: Double = 0
    @State private var isDragging = false

    var body: some View {
        let start = CalendarGrid.minutesIntoDay(event.startDate)
        let length = max(30, event.endDate.timeIntervalSince(event.startDate) / 60)
        let changeable = calendarSync.canChange(event)
        HStack(spacing: Spacing.xs) {
            RoundedRectangle(cornerRadius: 2).fill(event.color).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title ?? "")
                    .font(.caption.weight(.medium))
                    .lineLimit(2)
                if length >= 45 || isDragging {
                    Text(event.startDate.addingTimeInterval(dragMinutes * 60), format: .dateTime.hour().minute())
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.xs)
        .frame(height: max(18, length * hourHeight / 60 - 1), alignment: .top)
        .background(event.color.opacity(isDragging ? 0.3 : 0.16), in: .rect(cornerRadius: 4))
        .overlay { if isDragging { RoundedRectangle(cornerRadius: 4).strokeBorder(event.color, lineWidth: 1.5) } }
        .shadow(radius: isDragging && !reduceMotion ? 4 : 0)
        .offset(y: (start + dragMinutes) * hourHeight / 60)
        .onTapGesture { if changeable { edit(event) } }
        .gesture(DragGesture(minimumDistance: 4)
            .onChanged { value in
                guard changeable else { return }
                isDragging = true
                dragMinutes = CalendarGrid.snappedMinutes(forDrag: value.translation.height, hourHeight: hourHeight)
            }
            .onEnded { value in
                let minutes = CalendarGrid.snappedMinutes(forDrag: value.translation.height, hourHeight: hourHeight)
                isDragging = false
                dragMinutes = 0
                guard changeable, minutes != 0 else { return }
                calendarSync.move(event, to: event.startDate.addingTimeInterval(minutes * 60))
            })
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(changeable ? .isButton : [])
        .accessibilityAction(named: Text("Edit Event")) { if changeable { edit(event) } }
        .help(changeable ? String(localized: "Drag to move; click to edit") : String(localized: "This calendar can't be changed"))
    }
}

extension EKEvent {
    /// The colour of the event's calendar, as the person set it in Calendar.
    var color: Color {
        Color(cgColor: calendar?.cgColor ?? CGColor(gray: 0.5, alpha: 1))
    }
}
