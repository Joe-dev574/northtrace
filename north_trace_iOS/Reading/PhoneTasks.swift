//
//  PhoneTasks.swift
//  north_trace_iOS
//
//  Tasks on iPhone and iPad (Joseph, 2026-12-29): Today works both ways. Ticking, changing
//  the due date and adding a task go through the same `UserTask` functions as the Mac, in one
//  undo step, and iCloud carries the change. The phone never talks to Reminders or Calendar;
//  the Mac's sync does that when it sees the task. Notes stay read-only.
//

import Core
import Design
import SwiftData
import SwiftUI

enum PhoneTaskEdit {
    /// One named undo step. The scene's undo manager is attached the first time, so a later
    /// shake-to-undo reaches the same history the change was recorded in.
    @discardableResult
    static func step<Result>(
        _ name: String, context: ModelContext, undoManager: UndoManager?, _ change: () -> Result
    ) -> Result {
        if context.undoManager == nil { context.undoManager = undoManager }
        return UndoStep.perform(name, undoManager: context.undoManager, change)
    }

    /// The same priority colours as the Mac task row.
    static func priorityColor(_ priority: TaskPriority, theme: WorkspaceTheme) -> Color {
        switch priority {
        case .urgent: .danger
        case .high: .attention
        case .medium: theme.tint
        case .low: theme.secondaryTextColor
        }
    }
}

/// One task on Today: a tick, and the title which opens it.
struct PhoneTaskRow: View {
    let task: UserTask
    let now: Date
    let theme: WorkspaceTheme
    let open: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.undoManager) private var undoManager
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if task.isLive {
            let large = typeSize.isAccessibilitySize
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Button(action: toggle) {
                    Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(task.isCompleted ? AnyShapeStyle(theme.tint) : AnyShapeStyle(priorityColor))
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(task.isCompleted ? Text("Reopen") : Text("Complete"))

                Button(action: open) {
                    VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                        Text(title)
                            .strikethrough(task.isCompleted)
                            .foregroundStyle(task.isCompleted ? theme.secondaryTextColor : theme.primaryTextColor)
                            .lineLimit(large ? nil : 2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        details(large: large)
                    }
                }
                .buttonStyle(.plain)
                if task.isFlagged {
                    Image(systemName: "flag.fill")
                        .imageScale(.small)
                        .foregroundStyle(.attention)
                        .accessibilityLabel(Text("Flagged"))
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAction(named: task.isCompleted ? Text("Reopen") : Text("Complete")) { toggle() }
            .accessibilityAction(named: Text("Open Task")) { open() }
        }
    }

    private var title: String {
        task.title.isEmpty ? String(localized: "Untitled Task") : task.title
    }

    private var priorityColor: Color {
        PhoneTaskEdit.priorityColor(task.priority, theme: theme)
    }

    @ViewBuilder
    private func details(large: Bool) -> some View {
        let stack = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs / 2))
                          : AnyLayout(HStackLayout(spacing: Spacing.sm))
        stack {
            if let due = task.dueDate {
                Label {
                    Text(due, format: .relative(presentation: .named))
                } icon: {
                    Image(systemName: "calendar")
                }
                .foregroundStyle(task.isOverdue(now: now) ? AnyShapeStyle(.danger) : AnyShapeStyle(theme.secondaryTextColor))
            }
            if let project = task.project {
                Label(project.title, systemImage: "square.stack.3d.up")
                    .foregroundStyle(theme.secondaryTextColor)
            }
        }
        .labelStyle(.titleAndIcon)
        .font(.caption)
        .lineLimit(large ? nil : 1)
    }

    private func toggle() {
        let change = {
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
        if reduceMotion { change() } else { withAnimation(.easeInOut(duration: 0.2), change) }
    }
}

/// A task made on the phone, due today unless the date is moved. It syncs; the Mac files it.
struct NewPhoneTaskSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.undoManager) private var undoManager

    @State private var title = ""
    @State private var due = UserTask.dueToday()

    var body: some View {
        NavigationStack {
            Form {
                TextField("What needs doing?", text: $title)
                DatePicker("Due", selection: $due)
            }
            .navigationTitle("New Task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: dismiss.callAsFunction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: add)
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func add() {
        let made = PhoneTaskEdit.step(String(localized: "New Task"), context: context, undoManager: undoManager) {
            UserTask.makeNew(titled: title, in: .all, dueDate: due, context: context)
        }
        if made != nil { dismiss() }
    }
}

/// A task in a read-only list (Search and the readers): its title, and when it's due.
struct TaskReaderRow: View {
    let task: UserTask
    let now: Date

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let large = typeSize.isAccessibilitySize
        let details = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs / 2))
                            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        VStack(alignment: .leading, spacing: Spacing.xs / 2) {
            Text(task.title.isEmpty ? String(localized: "Untitled Task") : task.title)
                .lineLimit(large ? nil : 2)
            details {
                if let due = task.dueDate {
                    Label {
                        Text(due, format: .relative(presentation: .named))
                    } icon: {
                        Image(systemName: "calendar")
                    }
                    .foregroundStyle(task.isOverdue(now: now) ? AnyShapeStyle(.danger) : AnyShapeStyle(.secondary))
                }
                if let project = task.project {
                    Label(project.title, systemImage: "square.stack.3d.up")
                        .foregroundStyle(.secondary)
                }
            }
            .labelStyle(.titleAndIcon)
            .font(.caption)
            .lineLimit(large ? nil : 1)
        }
    }
}
