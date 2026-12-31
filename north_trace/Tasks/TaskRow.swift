//
//  TaskRow.swift
//  north_trace
//
//  Ported from Helix 1's TaskRowView.swift and TaskCardView.swift (Phase 6, file 75): one task in
//  a list, with its tick, its right-click menu and the VoiceOver actions. TaskChip.swift isn't
//  ported: only the Calendar used it, and Calendar comes after the first release. The actions
//  are `UserTask+Actions` (Core). Changes from Helix:
//  - A plain list row drawn by the List (selection, focus and VoiceOver as elsewhere). Helix
//    drew a card with its own background, a gradient, a coloured accent bar, hover scaling and
//    a tint glow.
//  - Priority wording and colour from one place (`TaskPriority.displayName`, `tint`). VoiceOver
//    read a different mapping from the card (it called a High task "Medium priority"), and the
//    card's labels were English text built in the view.
//  - Every change goes through the model, one named undo step each: Complete / Reopen, Flag,
//    Add to Today (due today, never overdue on arrival), Duplicate, Move to Folder / Project,
//    Create Note, Move to Trash. Helix set properties directly, asked before a Trash move that
//    Undo reverses, and offered Delete Permanently.
//  - Dragging carries the task's `NavigationTarget` (the sidebar's drop type); Helix dragged its
//    id as plain text.
//  Dropped: the Capture sorting menu (Capture is its own model, reviewed in its own screen),
//  links and photos read out of the task's text (no data hidden in text), Copy Link (`helix://`
//  links) and the hard delete. Pushing a completed task to Reminders joins with file 77.
//

import Core
import Design
import SwiftData
import SwiftUI

struct TaskRow: View {
    let task: UserTask
    /// Whether to say which project the task is in (not in the project's own list).
    var showsProject = true
    let folders: [Folder]
    let projects: [Project]

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue

    var body: some View {
        // A row can redraw for its task after a purge removed it, before the list drops it.
        if task.isLive {
            row
                .draggable(NavigationTarget.task(task.id)) {
                    Label(displayTitle, systemImage: "checklist").padding(Spacing.sm)
                }
                .contextMenu { menu }
                .accessibilityAction(named: task.isCompleted ? Text("Reopen") : Text("Complete")) { toggleCompletion() }
                .accessibilityAction(named: task.isFlagged ? Text("Remove Flag") : Text("Flag")) { toggleFlag() }
        }
    }

    private var displayTitle: String {
        task.title.isEmpty ? String(localized: "Untitled Task") : task.title
    }

    private var row: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        return HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Button(action: toggleCompletion) {
                Label(task.isCompleted ? "Reopen" : "Complete",
                      systemImage: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .labelStyle(.iconOnly)
                    .font(.title3)
                    .foregroundStyle(task.isCompleted ? AnyShapeStyle(.tint) : AnyShapeStyle(task.priority.tint(theme)))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .help(task.isCompleted ? "Reopen" : "Complete")

            VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                Text(displayTitle)
                    .strikethrough(task.isCompleted)
                    .foregroundStyle(task.isCompleted || task.title.isEmpty ? theme.secondaryText : theme.primaryText)
                    .lineLimit(2)
                details(theme)
            }
            Spacer(minLength: 0)
            if task.isFlagged {
                Image(systemName: "flag.fill")
                    .imageScale(.small)
                    .foregroundStyle(.attention)
                    .accessibilityLabel(Text("Flagged"))
            }
        }
        .padding(.vertical, Spacing.xs / 2)
        .accessibilityElement(children: .combine)
    }

    /// Priority, due date, project and tags: what an open task needs at a glance.
    @ViewBuilder
    private func details(_ theme: WorkspaceTheme) -> some View {
        let tags = task.liveTags
        let parts = !task.isCompleted && (task.priority != .low || task.dueDate != nil)
        if parts || (showsProject && task.project != nil) || !tags.isEmpty {
            HStack(spacing: Spacing.sm) {
                if !task.isCompleted, task.priority != .low {
                    Text(task.priority.displayName)
                        .foregroundStyle(task.priority.tint(theme))
                }
                if !task.isCompleted, let due = task.dueDate {
                    Label {
                        Text(due, format: .relative(presentation: .named))
                    } icon: {
                        Image(systemName: "calendar")
                    }
                    .foregroundStyle(task.isOverdue() ? AnyShapeStyle(.danger) : AnyShapeStyle(theme.secondaryText))
                }
                if showsProject, let project = task.project {
                    Label(project.title, systemImage: "square.stack.3d.up")
                }
                if !tags.isEmpty {
                    Label(tags.map(\.name).formatted(.list(type: .and, width: .narrow)), systemImage: "tag")
                }
            }
            .labelStyle(.titleAndIcon)
            .font(.caption)
            .lineLimit(1)
            .foregroundStyle(theme.secondaryText)
        }
    }

    // MARK: - Menu

    @ViewBuilder
    private var menu: some View {
        Button(task.isCompleted ? "Reopen" : "Complete", systemImage: task.isCompleted ? "circle" : "checkmark.circle") {
            toggleCompletion()
        }
        Button(task.isFlagged ? "Remove Flag" : "Flag", systemImage: task.isFlagged ? "flag.slash" : "flag") {
            toggleFlag()
        }
        if !task.isCompleted {
            Button("Add to Today", systemImage: "sun.max") {
                step(String(localized: "Add to Today")) { task.scheduleForToday() }
            }
        }
        Divider()
        Button("Duplicate", systemImage: "plus.square.on.square") {
            let copy = step(String(localized: "Duplicate Task")) { task.duplicate() }
            try? context.save()
            router.show(.task(copy.id))
        }
        Menu("Move to Folder", systemImage: "folder") {
            Button("No Folder") { step(String(localized: "Move to Folder")) { task.file(in: nil) } }
            Divider()
            ForEach(folders) { folder in
                Button(folder.pathName) { step(String(localized: "Move to Folder")) { task.file(in: folder) } }
                    .disabled(task.folder === folder)
            }
        }
        Menu("Move to Project", systemImage: "square.stack.3d.up") {
            Button("No Project") { step(String(localized: "Move to Project")) { task.assign(to: nil) } }
            Divider()
            ForEach(projects) { project in
                Button(project.title) { step(String(localized: "Move to Project")) { task.assign(to: project) } }
                    .disabled(task.project === project)
            }
        }
        Button("Create Note from Task", systemImage: "note.text.badge.plus") {
            let note = step(String(localized: "Create Note")) { task.makeNote(by: .thisMac) }
            // Saved first, so the note's identity is final before the window keeps it.
            try? context.save()
            router.open(.note(note.id))
        }
        Divider()
        Button("Move to Trash", systemImage: "trash", role: .destructive) {
            if router.detail == .task(task.id) { router.show(nil) }
            step(String(localized: "Move to Trash")) { task.moveToTrash() }
        }
    }

    // MARK: - Actions

    private func toggleCompletion() {
        withAnimation(.easeInOut(duration: 0.2)) {
            if task.isCompleted {
                step(String(localized: "Reopen Task")) { task.reopen() }
            } else {
                step(String(localized: "Complete Task")) { task.complete() }
            }
        }
    }

    private func toggleFlag() {
        step(task.isFlagged ? String(localized: "Remove Flag") : String(localized: "Flag")) {
            task.setFlagged(!task.isFlagged)
        }
    }

    @discardableResult
    private func step<Result>(_ name: String, _ change: () -> Result) -> Result {
        UndoStep.perform(name, undoManager: context.undoManager, change)
    }
}

extension TaskPriority {
    /// The priority's colour: danger for Urgent, attention for High, the theme's tint for
    /// Medium, and quiet for Low. (Core holds no colours.)
    func tint(_ theme: WorkspaceTheme) -> Color {
        switch self {
        case .urgent: .danger
        case .high: .attention
        case .medium: theme.tint
        case .low: theme.secondaryTextColor
        }
    }
}

#Preview {
    // An in-memory store, as the tests use; previews never open the real one.
    if let container = try? CoreSchema.makeInMemoryContainer() {
        let task = UserTask(title: "Book the venue", dueDate: .now.addingTimeInterval(86_400), priority: .high)
        let _ = container.mainContext.insert(task)
        let _ = task.setFlagged(true)
        List {
            TaskRow(task: task, folders: [], projects: [])
        }
        .modelContainer(container)
        .environment(AppRouter())
        .frame(width: 380, height: 120)
    }
}
