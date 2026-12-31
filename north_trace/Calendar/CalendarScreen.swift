//
//  CalendarScreen.swift
//  north_trace
//
//  Ported from Helix 1's Views/Calendar/CalendarView.swift (Phase 10d; split): the Calendar
//  section, a month grid or a day timeline of your events beside the tasks due. This file is
//  the frame: the toolbar (with New Event), the mode, the shown date, and reading events for
//  it; the month is `CalendarMonthGrid`, the day `CalendarDayTimeline`, editing an event
//  `CalendarEventEditor`, a new one `NewCalendarEventSheet`.
//  Changes from Helix:
//  - A fixed toolbar (Previous, Today, Next, Month/Day) instead of a header bar of plain
//    buttons, one of them a hard-coded blue "Today".
//  - Events are read for what's on screen when the date, the mode or Calendar changes
//    (`CalendarSync.changeCount`); Helix asked for access when the screen first opened.
//    With Calendar off on this Mac, the tasks due still show, with a note pointing to Settings.
//  - A task opens in the detail column through the router (Helix bound a `ContentItem`).
//  Dropped: the 24-hour preference (the Mac's own time format applies) and the iOS branch.
//

import Core
import Design
import EventKit
import SwiftData
import SwiftUI

struct CalendarScreen: View {

    /// What the screen shows. Stored for the window (`@SceneStorage`); never rename the raw values.
    enum Mode: String, CaseIterable, Identifiable {
        case month, day

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .month: String(localized: "Month")
            case .day: String(localized: "Day")
            }
        }
    }

    @Environment(CalendarSync.self) private var calendarSync
    @SceneStorage("calendar.mode") private var storedMode = Mode.month.rawValue
    @State private var date = Date.now
    @State private var events: [EKEvent] = []
    @State private var editing: EKEvent?
    @State private var showsNewEvent = false
    @Query(filter: #Predicate<UserTask> { $0.deletedAt == nil && !$0.isCompleted && $0.dueDate != nil })
    private var tasks: [UserTask]

    private var mode: Mode { Mode(rawValue: storedMode) ?? .month }

    var body: some View {
        VStack(spacing: 0) {
            if calendarSync.status != .on { offNote }
            switch mode {
            case .month:
                CalendarMonthGrid(date: date, events: events, tasks: tasks) { day in
                    date = day
                    storedMode = Mode.day.rawValue
                }
            case .day:
                CalendarDayTimeline(date: $date, events: events, tasks: tasks) { editing = $0 }
            }
        }
        .navigationTitle(title)
        .toolbar { toolbar }
        // Read again when the shown span or Calendar itself changes.
        .task(id: LoadKey(date: date, mode: mode, changes: calendarSync.changeCount, status: calendarSync.status)) {
            loadEvents()
        }
        .sheet(item: Binding(get: { editing.map(EditedEvent.init) }, set: { if $0 == nil { editing = nil } })) { edited in
            CalendarEventEditor(event: edited.event)
        }
        .sheet(isPresented: $showsNewEvent) {
            NewCalendarEventSheet(day: date)
        }
    }

    private var title: String {
        switch mode {
        case .month: date.formatted(.dateTime.month(.wide).year())
        case .day: date.formatted(.dateTime.weekday(.wide).month(.wide).day())
        }
    }

    private var offNote: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "calendar.badge.exclamationmark")
                .accessibilityHidden(true)
            Text("Calendar is off on this Mac, so only tasks due are shown. Turn it on in Settings ▸ Calendar to see your events.")
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            SettingsLink { Text("Open Settings") }
        }
        .font(.callout)
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
        .background(.bar)
    }

    // MARK: - Toolbar

    /// The same items in both modes: toolbars are fixed per screen.
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            ControlGroup {
                Button("Previous", systemImage: "chevron.left") { step(-1) }
                    .help(mode == .month ? "Previous Month" : "Previous Day")
                Button("Today") { date = .now }
                    .help("Go to Today")
                Button("Next", systemImage: "chevron.right") { step(1) }
                    .help(mode == .month ? "Next Month" : "Next Day")
            }
        }
        ToolbarItem(placement: .principal) {
            Picker("Show", selection: $storedMode) {
                ForEach(Mode.allCases) { mode in
                    Text(mode.displayName).tag(mode.rawValue)
                }
            }
            .pickerStyle(.segmented)
            .fixedSize()
        }
        ToolbarItem(placement: .primaryAction) {
            Button("New Event", systemImage: "plus") { showsNewEvent = true }
                .help("New Event")
        }
    }

    // MARK: - Actions

    private func step(_ amount: Int) {
        let unit: Calendar.Component = mode == .month ? .month : .day
        date = Calendar.current.date(byAdding: unit, value: amount, to: date) ?? date
    }

    private func loadEvents() {
        let range: Range<Date>? = switch mode {
        case .month: CalendarGrid.monthRange(containing: date)
        case .day:
            Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: date))
                .map { Calendar.current.startOfDay(for: date)..<$0 }
        }
        events = range.map(calendarSync.events(in:)) ?? []
    }

    private struct LoadKey: Equatable {
        let date: Date
        let mode: Mode
        let changes: Int
        let status: CalendarSync.Status
    }

    /// An event being edited, as a sheet item.
    private struct EditedEvent: Identifiable {
        let event: EKEvent
        var id: String { event.listID }
    }
}
