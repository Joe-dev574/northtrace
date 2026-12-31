//
//  CalendarEventEditor.swift
//  north_trace
//
//  Ported from Helix 1's EventEditPopover in Views/Calendar/DayCell.swift (Phase 10d): edit an
//  event's title and times, or delete it. Changes from Helix:
//  - Saving and deleting go through `CalendarSync` (one place that refuses calendars that
//    can't be changed); a save that fails says so instead of closing as if it worked.
//  - Delete asks first; Helix deleted at once, with no undo in Calendar.
//  - Moving the start keeps the event's length, as in Helix.
//

import Design
import EventKit
import SwiftUI

struct CalendarEventEditor: View {
    let event: EKEvent

    @Environment(CalendarSync.self) private var calendarSync
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var start = Date.now
    @State private var end = Date.now
    @State private var confirmsDelete = false
    @State private var failed = false
    @FocusState private var titleFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(spacing: Spacing.sm) {
                RoundedRectangle(cornerRadius: 3).fill(event.color).frame(width: 4, height: 28)
                TextField("Event Title", text: $title)
                    .font(.headline)
                    .textFieldStyle(.plain)
                    .focused($titleFocused)
            }
            Form {
                DatePicker("Starts", selection: $start)
                    .onChange(of: start) { old, new in end = new.addingTimeInterval(end.timeIntervalSince(old)) }
                DatePicker("Ends", selection: $end, in: start...)
                if let name = event.calendar?.title {
                    LabeledContent("Calendar", value: name)
                }
            }
            if failed {
                Label("Calendar didn't save the change. Try again, or change it in Calendar.", systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(Color.danger)
            }
            HStack {
                Button("Delete Event…", role: .destructive) { confirmsDelete = true }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(Spacing.lg)
        .frame(minWidth: 360)
        .onAppear {
            title = event.title ?? ""
            start = event.startDate
            end = event.endDate
            titleFocused = true
        }
        .confirmationDialog("Delete “\(title)”?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Delete Event", role: .destructive) {
                if calendarSync.delete(event) { dismiss() } else { failed = true }
            }
        } message: {
            Text("It's deleted from Calendar on all your devices. This can't be undone in NorthTrace.")
        }
    }

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if calendarSync.update(event, title: trimmed, start: start, end: end) { dismiss() } else { failed = true }
    }
}
