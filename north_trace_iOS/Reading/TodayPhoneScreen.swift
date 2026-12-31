//
//  TodayPhoneScreen.swift
//  north_trace_iOS
//
//  Today on iPhone and iPad. The counts and the due list are Core's (`TaskBadges`,
//  `TodaySnapshot.dueByToday`, `Note.daily(for:in:)`), so the phone and the Mac agree.
//  Joseph, 2026-12-29: this screen works both ways. Tick a task, change its date on the task
//  screen, or add one here; iCloud carries it. The layout follows the Mac's Today cards
//  instead of a plain list.
//

import Core
import Design
import SwiftData
import SwiftUI

struct TodayPhoneScreen: View {
    @Environment(\.modelContext) private var context
    @Environment(\.undoManager) private var undoManager
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @Query(filter: #Predicate<UserTask> { $0.deletedAt == nil }) private var tasks: [UserTask]
    @Query(filter: #Predicate<Note> { $0.dailyKey != nil && $0.deletedAt == nil }) private var dailyNotes: [Note]

    @State private var showsNewTask = false

    var body: some View {
        ReadingSplitView { selection in
            let now = Date.now
            let theme = WorkspaceTheme(storedValue: storedTheme)
            let due = TodaySnapshot.dueByToday(tasks, now: now)
            let badges = TaskBadges(tasks: tasks.filter(\.isLive), now: now)
            let todaysNote = dailyNotes.isEmpty ? nil : Note.daily(for: now, in: context)
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    greeting(now: now, theme: theme, badges: badges)
                    counts(badges, theme: theme)
                    dueList(due, now: now, theme: theme, selection: selection)
                    noteCard(todaysNote, theme: theme, selection: selection)
                }
                .padding(Spacing.md)
            }
            .background(theme.surfaceColor(.canvas))
            .navigationTitle("Today")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("New Task", systemImage: "plus") { showsNewTask = true }
                }
            }
            .sheet(isPresented: $showsNewTask) { NewPhoneTaskSheet() }
            .onAppear {
                if context.undoManager == nil { context.undoManager = undoManager }
            }
        }
    }

    private func greeting(now: Date, theme: WorkspaceTheme, badges: TaskBadges) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            greetingText(for: now)
                .font(.screenTitle)
                .foregroundStyle(theme.primaryTextColor)
            Text(now.formatted(date: .complete, time: .omitted))
                .foregroundStyle(theme.secondaryTextColor)
            if badges.today > 0 || badges.overdue > 0 {
                Text(summary(today: badges.today, overdue: badges.overdue))
                    .font(.callout)
                    .foregroundStyle(badges.overdue > 0 ? AnyShapeStyle(.danger) : AnyShapeStyle(theme.secondaryTextColor))
            }
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(theme)
    }

    private func counts(_ badges: TaskBadges, theme: WorkspaceTheme) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: Spacing.sm), GridItem(.flexible(), spacing: Spacing.sm)],
                  spacing: Spacing.sm) {
            countTile(String(localized: "Open"), badges.allTasks, "list.bullet", theme.tint, theme)
            countTile(String(localized: "Overdue"), badges.overdue, "exclamationmark.triangle",
                      badges.overdue > 0 ? .danger : theme.tint, theme)
            countTile(String(localized: "Upcoming"), badges.upcoming, "clock", .attention, theme)
            countTile(String(localized: "Flagged"), badges.flagged, "flag.fill", theme.tint, theme)
        }
    }

    private func countTile(_ title: String, _ value: Int, _ symbol: String, _ tint: Color, _ theme: WorkspaceTheme) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Label(title, systemImage: symbol)
                .font(.sectionHeader)
                .foregroundStyle(tint)
                .labelStyle(.titleAndIcon)
            Text(value, format: .number)
                .font(.title.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(theme.primaryTextColor)
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(theme)
        .accessibilityElement(children: .combine)
    }

    private func dueList(_ due: [UserTask], now: Date, theme: WorkspaceTheme, selection: Binding<ReadTarget?>) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("Due Today")
                .font(.sectionHeader)
                .foregroundStyle(theme.secondaryTextColor)
            if due.isEmpty {
                Label("You're all clear: nothing is due today.", systemImage: "checkmark.circle")
                    .font(.callout)
                    .foregroundStyle(theme.secondaryTextColor)
            } else {
                ForEach(due) { task in
                    PhoneTaskRow(task: task, now: now, theme: theme) {
                        selection.wrappedValue = .task(task)
                    }
                    if task.id != due.last?.id { Divider() }
                }
            }
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(theme)
    }

    private func noteCard(_ note: Note?, theme: WorkspaceTheme, selection: Binding<ReadTarget?>) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("Today's Note")
                .font(.sectionHeader)
                .foregroundStyle(theme.secondaryTextColor)
            if let note, !note.isInTrash {
                Button {
                    selection.wrappedValue = .note(note)
                } label: {
                    Label(note.title.isEmpty ? String(localized: "Today's Note") : note.title,
                          systemImage: "calendar.day.timeline.left")
                        .foregroundStyle(theme.primaryTextColor)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            } else {
                Text("No note for today yet. Open Today's Note on your Mac to start one.")
                    .font(.callout)
                    .foregroundStyle(theme.secondaryTextColor)
            }
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(theme)
    }

    private func greetingText(for now: Date) -> Text {
        switch TodaySnapshot.Greeting(hour: Calendar.current.component(.hour, from: now)) {
        case .morning: Text("Good morning")
        case .afternoon: Text("Good afternoon")
        case .evening: Text("Good evening")
        }
    }

    private func summary(today: Int, overdue: Int) -> String {
        switch (today, overdue) {
        case (_, 0): String(localized: "\(today) due today")
        case (0, _): String(localized: "\(overdue) overdue")
        default: String(localized: "\(today) due today, \(overdue) overdue")
        }
    }
}
