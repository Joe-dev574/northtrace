//
//  DueDateField.swift
//  north_trace
//
//  Ported from Helix 1's NLPDateField.swift (Phase 6, file 73): a due-date field that takes
//  what the person types ("tomorrow 3pm", "next Friday", "May 15"), shows the date it read, and
//  offers a calendar. The reading is `DueDateParser` (Core). Changes from Helix:
//  - The field follows its date: when the date changes elsewhere (the calendar, another task
//    on screen), the text shows it. Helix filled the text once, on appear, and needed a
//    `suppressParse` flag reset by a `Task` to stop its own updates from being read back.
//    Here the text is read only when the person types it (`typed`).
//  - Wording and colours from the screen: the date in the person's format and relative to
//    today, and a plain message when nothing was read, in the theme's colours. Helix used fixed
//    blue, green and red, and English messages built in the parser.
//  - The calendar popover sizes itself (Helix fixed it at 300 points).
//  New Task and the task screen use it (file 76).
//

import Core
import Design
import SwiftUI

struct DueDateField: View {
    @Binding var date: Date?

    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @State private var text = ""
    /// The text the person typed, as opposed to text the field wrote to show a date.
    @State private var typed = false
    @State private var showsCalendar = false

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(spacing: Spacing.sm) {
                Image(systemName: "calendar")
                    .foregroundStyle(date == nil ? AnyShapeStyle(theme.secondaryText) : AnyShapeStyle(.tint))
                    .accessibilityHidden(true)
                TextField("Due date", text: Binding(get: { text }, set: { newText in
                    text = newText
                    typed = true
                    read(newText)
                }), prompt: Text("Due date, like “tomorrow 3pm”"))
                .textFieldStyle(.plain)
                if date != nil || !text.isEmpty {
                    Button {
                        text = ""
                        typed = false
                        date = nil
                    } label: {
                        Label("Clear Due Date", systemImage: "xmark.circle.fill").labelStyle(.iconOnly)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.secondaryText)
                    .help("Clear Due Date")
                }
                Button { showsCalendar.toggle() } label: {
                    Label("Choose a Date", systemImage: "calendar.badge.clock").labelStyle(.iconOnly)
                }
                .buttonStyle(.plain)
                .foregroundStyle(theme.secondaryText)
                .help("Choose a Date")
                .popover(isPresented: $showsCalendar, arrowEdge: .bottom) { calendar }
            }
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xs)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: Radius.chip / 2))
            status(theme)
        }
        .onAppear { show(date) }
        // The date changed elsewhere (the calendar, another task on screen): show it. A date
        // that matches what was typed is the field's own reading coming back.
        .onChange(of: date) { _, newDate in
            if !typed || DueDateParser.parse(text) != newDate { show(newDate) }
        }
    }

    /// What the field read, or that it read nothing, under the field.
    @ViewBuilder
    private func status(_ theme: WorkspaceTheme) -> some View {
        if typed, !text.trimmingCharacters(in: .whitespaces).isEmpty {
            if let date {
                Text("Due \(date, format: .dateTime.weekday(.wide).month().day().hour().minute()), \(date, format: .relative(presentation: .named))")
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
            } else {
                Text("NorthTrace didn't recognise a date there. Try “tomorrow 3pm” or “May 15”.")
                    .font(.caption)
                    .foregroundStyle(Color.attention)
            }
        }
    }

    private var calendar: some View {
        DatePicker("Due Date", selection: Binding(get: { date ?? .now }, set: { picked in
            typed = false
            date = picked
            show(picked)
            showsCalendar = false
        }), displayedComponents: [.date, .hourAndMinute])
        .datePickerStyle(.graphical)
        .labelsHidden()
        .padding(Spacing.md)
    }

    /// The person typed: the date follows what's read, and text with no date in it clears the
    /// date (so a date that's no longer on screen is never saved by mistake).
    private func read(_ newText: String) {
        date = DueDateParser.parse(newText)
    }

    /// Shows a date written by the field, not read from typing.
    private func show(_ shown: Date?) {
        typed = false
        text = shown.map { $0.formatted(.dateTime.month().day().year().hour().minute()) } ?? ""
    }
}

#Preview {
    @Previewable @State var date: Date?
    DueDateField(date: $date)
        .padding()
        .frame(width: 360)
}
