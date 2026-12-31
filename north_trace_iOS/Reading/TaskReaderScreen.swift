//
//  TaskReaderScreen.swift
//  north_trace_iOS
//
//  One task on iPhone and iPad. Joseph, 2026-12-29: ticking it and changing its due date work
//  here, through the same model functions as the Mac, and sync back. The title, details and
//  linked notes stay as they are; notes open in the reader. The cards match Today's.
//

import Core
import Design
import SwiftData
import SwiftUI

struct TaskReaderScreen: View {
    let task: UserTask

    @Environment(\.modelContext) private var context
    @Environment(\.undoManager) private var undoManager
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @State private var pickedDue = Date.now

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.md) {
                header(theme)
                dueCard(theme)
                if let details = task.details, !details.isEmpty {
                    sectionCard(String(localized: "Details"), theme: theme) {
                        Text(details)
                            .foregroundStyle(theme.primaryTextColor)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                let notes = (task.linkedNotes ?? []).filter { !$0.isInTrash }
                if !notes.isEmpty {
                    sectionCard(String(localized: "Linked Notes"), theme: theme) {
                        ForEach(notes) { note in
                            NoteLink(note: note)
                            if note.id != notes.last?.id { Divider() }
                        }
                    }
                }
            }
            .padding(Spacing.md)
        }
        .background(theme.surfaceColor(.canvas))
        .navigationTitle("Task")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if context.undoManager == nil { context.undoManager = undoManager }
            pickedDue = task.dueDate ?? UserTask.dueToday()
        }
    }

    private func header(_ theme: WorkspaceTheme) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Button(action: toggle) {
                Label {
                    Text(task.title.isEmpty ? String(localized: "Untitled Task") : task.title)
                        .font(.screenTitle)
                        .strikethrough(task.isCompleted)
                        .foregroundStyle(task.isCompleted ? theme.secondaryTextColor : theme.primaryTextColor)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } icon: {
                    Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(task.isCompleted ? AnyShapeStyle(theme.tint) : AnyShapeStyle(PhoneTaskEdit.priorityColor(task.priority, theme: theme)))
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.isCompleted ? Text("Reopen") : Text("Complete"))
            .accessibilityValue(task.isCompleted ? Text("Done") : Text("Not done"))

            HStack(spacing: Spacing.sm) {
                StatusBadge(task.priority.displayName, tint: PhoneTaskEdit.priorityColor(task.priority, theme: theme), size: .prominent)
                if task.isFlagged {
                    StatusBadge(String(localized: "Flagged"), systemImage: "flag.fill", tint: .attention, size: .prominent)
                }
            }
            if let project = task.project {
                meta(String(localized: "Project"), project.title, "square.stack.3d.up", theme)
            }
            if let folder = task.folder {
                meta(String(localized: "Folder"), folder.name, "folder", theme)
            }
            let tags = task.liveTags
            if !tags.isEmpty {
                meta(String(localized: "Tags"), tags.map(\.name).formatted(.list(type: .and, width: .narrow)), "tag", theme)
            }
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(theme)
    }

    private func dueCard(_ theme: WorkspaceTheme) -> some View {
        sectionCard(String(localized: "Due"), theme: theme) {
            if let due = task.dueDate {
                Text(due, format: .relative(presentation: .named))
                    .foregroundStyle(task.isOverdue(now: .now) ? AnyShapeStyle(.danger) : AnyShapeStyle(theme.primaryTextColor))
            } else {
                Text("No due date")
                    .foregroundStyle(theme.secondaryTextColor)
            }
            HStack(spacing: Spacing.sm) {
                Button("Today") { reschedule(UserTask.dueToday()) }
                Button("Tomorrow") { reschedule(tomorrow) }
            }
            .buttonStyle(.bordered)
            DatePicker("Date", selection: $pickedDue)
            Button("Use This Date") { reschedule(pickedDue) }
                .buttonStyle(.borderedProminent)
            if task.dueDate != nil {
                Button("Clear Due Date") { reschedule(nil) }
                    .buttonStyle(.bordered)
            }
        }
    }

    private func sectionCard<Content: View>(_ title: String, theme: WorkspaceTheme, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(title)
                .font(.sectionHeader)
                .foregroundStyle(theme.secondaryTextColor)
            content()
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(theme)
    }

    private func meta(_ label: String, _ value: String, _ symbol: String, _ theme: WorkspaceTheme) -> some View {
        Label {
            Text("\(label): \(value)")
        } icon: {
            Image(systemName: symbol)
        }
        .font(.callout)
        .foregroundStyle(theme.secondaryTextColor)
        .labelStyle(.titleAndIcon)
    }

    private var tomorrow: Date {
        Calendar.current.date(byAdding: .day, value: 1, to: UserTask.dueToday()) ?? UserTask.dueToday()
    }

    private func toggle() {
        if task.isCompleted {
            PhoneTaskEdit.step(String(localized: "Reopen Task"), context: context, undoManager: undoManager) {
                task.reopen()
            }
        } else {
            PhoneTaskEdit.step(String(localized: "Complete Task"), context: context, undoManager: undoManager) {
                task.complete()
            }
        }
    }

    private func reschedule(_ date: Date?) {
        PhoneTaskEdit.step(String(localized: "Change Due Date"), context: context, undoManager: undoManager) {
            task.setDueDate(date)
        }
        if let date { pickedDue = date }
    }
}
