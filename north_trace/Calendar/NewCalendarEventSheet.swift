//
//  NewCalendarEventSheet.swift
//  north_trace
//
//  Ported from Helix 1's Views/Calendar/NewCalendarEventSheet.swift (Phase 10d): a new event,
//  with its title, place, times, calendar, alert, link and notes, and optionally a task it
//  belongs to. Changes from Helix:
//  - A linked task makes the event that task's Calendar event (`CalendarSync.createEvent`):
//    in NorthTrace's calendar, with the task's title, its due date moved to the start and Add
//    to Calendar on, kept in step by the sync on every Mac. Helix stored this Mac's local event
//    id on the task, which another Mac couldn't use. The task's changes are one undo step.
//  - It starts at the next whole hour today, otherwise 9:00 (Core's `CalendarGrid.defaultStart`);
//    Helix always used 9:00.
//  - Alert names are translatable; Helix used English raw values as labels. Icons use the
//    theme and system colours (Helix fixed red and blue).
//  - A save that fails says so; with Calendar off, Add explains why it's greyed out.
//  Dropped: the iOS branch (Calendar is Mac only).
//

import Core
import Design
import EventKit
import SwiftData
import SwiftUI

struct NewCalendarEventSheet: View {
    let day: Date

    @Environment(CalendarSync.self) private var calendarSync
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<UserTask> { $0.deletedAt == nil && !$0.isCompleted }, sort: \UserTask.title)
    private var tasks: [UserTask]
    @State private var draft = NewEventDraft()
    @State private var alert = Alert.none
    @State private var linkedTaskID: UUID?
    @State private var calendars: [EKCalendar] = []
    @State private var failed = false
    @FocusState private var titleFocused: Bool

    /// The alerts offered, from none to a day before.
    enum Alert: CaseIterable, Identifiable {
        case none, atStart, fiveMinutes, fifteenMinutes, thirtyMinutes, oneHour, oneDay

        var id: Self { self }

        var offset: TimeInterval? {
            switch self {
            case .none: nil
            case .atStart: 0
            case .fiveMinutes: 5 * 60
            case .fifteenMinutes: 15 * 60
            case .thirtyMinutes: 30 * 60
            case .oneHour: 3_600
            case .oneDay: 86_400
            }
        }

        var displayName: String {
            switch self {
            case .none: String(localized: "None")
            case .atStart: String(localized: "At Time of Event")
            case .fiveMinutes: String(localized: "5 Minutes Before")
            case .fifteenMinutes: String(localized: "15 Minutes Before")
            case .thirtyMinutes: String(localized: "30 Minutes Before")
            case .oneHour: String(localized: "1 Hour Before")
            case .oneDay: String(localized: "1 Day Before")
            }
        }
    }

    private var linkedTask: UserTask? { tasks.first { $0.id == linkedTaskID } }
    private var canAdd: Bool {
        calendarSync.status == .on
            && (linkedTask != nil || !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $draft.title, prompt: Text(linkedTask?.title ?? String(localized: "New Event")))
                        .font(.title3.weight(.medium))
                        .focused($titleFocused)
                        .disabled(linkedTask != nil)
                    TextField("Location or Video Call", text: $draft.location)
                }
                Section {
                    Toggle("All-day", isOn: $draft.isAllDay)
                    DatePicker("Starts", selection: Binding(get: { draft.start }, set: moveStart),
                               displayedComponents: draft.isAllDay ? .date : [.date, .hourAndMinute])
                    DatePicker("Ends", selection: $draft.end, in: draft.start...,
                               displayedComponents: draft.isAllDay ? .date : [.date, .hourAndMinute])
                }
                Section {
                    if linkedTask == nil {
                        Picker("Calendar", selection: $draft.calendarID) {
                            ForEach(calendars, id: \.calendarIdentifier) { calendar in
                                Label {
                                    Text(calendar.title)
                                } icon: {
                                    Image(systemName: "circle.fill")
                                        .foregroundStyle(Color(cgColor: calendar.cgColor))
                                }
                                .tag(Optional(calendar.calendarIdentifier))
                            }
                        }
                    }
                    Picker("Alert", selection: $alert) {
                        ForEach(Alert.allCases) { Text($0.displayName).tag($0) }
                    }
                }
                Section {
                    Picker("Task", selection: $linkedTaskID) {
                        Text("None").tag(UUID?.none)
                        ForEach(tasks) { task in
                            Text(task.title.isEmpty ? String(localized: "Untitled Task") : task.title).tag(Optional(task.id))
                        }
                    }
                } header: {
                    Text("NorthTrace")
                } footer: {
                    Text(linkedTask == nil
                         ? "Link a task to make this its event: it goes in the NorthTrace calendar, takes the task's title, and moving it moves the task's due date."
                         : "The event goes in the NorthTrace calendar with the task's title. The task's due date becomes the event's start, and Add to Calendar turns on.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section("Details") {
                    if linkedTask == nil {
                        TextField("URL", text: $draft.url)
                    }
                    TextField("Notes", text: $draft.notes, axis: .vertical)
                        .lineLimit(3...8)
                }
                if failed {
                    Label("Calendar didn't save the event. Try again, or add it in Calendar.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Color.danger)
                }
                if calendarSync.status != .on {
                    Label("Calendar is off on this Mac. Turn it on in Settings ▸ Calendar to add events.", systemImage: "calendar.badge.exclamationmark")
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("New Event")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: add).disabled(!canAdd)
                }
            }
        }
        .frame(minWidth: 460, minHeight: 540)
        .onAppear {
            draft.start = CalendarGrid.defaultStart(on: day)
            draft.end = draft.start.addingTimeInterval(3_600)
            calendars = calendarSync.writableCalendars()
            draft.calendarID = calendarSync.defaultCalendarID ?? calendars.first?.calendarIdentifier
            titleFocused = true
        }
        .onChange(of: draft.isAllDay) { _, allDay in
            let calendar = Calendar.current
            if allDay {
                draft.start = calendar.startOfDay(for: draft.start)
                draft.end = max(draft.start, calendar.startOfDay(for: draft.end))
            } else {
                draft.start = CalendarGrid.defaultStart(on: draft.start)
                draft.end = draft.start.addingTimeInterval(3_600)
            }
        }
    }

    /// Moves the start and keeps the length (at least half an hour), as Helix did.
    private func moveStart(_ start: Date) {
        let length = max(1_800, draft.end.timeIntervalSince(draft.start))
        draft.start = start
        draft.end = start.addingTimeInterval(length)
    }

    private func add() {
        var draft = draft
        draft.alertOffset = alert.offset
        let saved: Bool
        if let task = linkedTask {
            // The task's new due date and Add to Calendar are one step in the undo history.
            saved = UndoStep.perform(String(localized: "Add Task to Calendar"), undoManager: context.undoManager) {
                calendarSync.createEvent(draft, linking: task)
            }
        } else {
            saved = calendarSync.createEvent(draft)
        }
        if saved { dismiss() } else { failed = true }
    }
}
