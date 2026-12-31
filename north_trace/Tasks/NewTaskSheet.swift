//
//  NewTaskSheet.swift
//  north_trace
//
//  Ported from Helix 1's NewTaskSheet.swift (Phase 6, file 76): a short sheet for a new task's
//  title, priority, project and due date. Changes from Helix:
//  - The task belongs to the list it's made in (`UserTask.makeNew(titled:in:)`): flagged in
//    Flagged, tagged in a tag's list, filed in a folder's, in a project's project. Helix set
//    only the project and Today's due date, so a task made in Flagged or a tag's list
//    disappeared from it at once.
//  - In Upcoming the due date starts as "today, still ahead" (`UserTask.dueToday`), so the new
//    task shows in the list it was made in.
//  - Priority names come from `TaskPriority.displayName` (Helix wrote its own English labels),
//    and the default is the model's one default, Low.
//  - Saved before the window keeps the new task's identity, as one named undo step. Pushing it
//    to Reminders joins with file 77 (Helix pushed every new task).
//  - The sheet sizes itself (Helix fixed it at 520 points).
//

import Core
import Design
import SwiftData
import SwiftUI

struct NewTaskSheet: View {
    let scope: TaskListing.Scope
    let created: (UserTask) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil && !$0.isArchived }, sort: \Project.title)
    private var projects: [Project]

    @State private var title = ""
    @State private var priority = TaskPriority.defaultPriority
    @State private var project: Project?
    @State private var dueDate: Date?
    @FocusState private var titleFocused: Bool

    private var canAdd: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("New Task").font(.headline)
            TextField("Title", text: $title, prompt: Text("What do you need to do?"))
                .font(.title3)
                .textFieldStyle(.plain)
                .focused($titleFocused)
                .onSubmit(add)
            HStack(spacing: Spacing.md) {
                Picker("Priority", selection: $priority) {
                    ForEach(TaskPriority.allCases) { priority in
                        Text(priority.displayName).tag(priority)
                    }
                }
                .fixedSize()
                Picker("Project", selection: $project) {
                    Text("No Project").tag(Project?.none)
                    ForEach(projects) { project in
                        Text(project.title).tag(Project?.some(project))
                    }
                }
                .fixedSize()
            }
            DueDateField(date: $dueDate)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add Task", action: add)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canAdd)
            }
        }
        .padding(Spacing.lg)
        .frame(minWidth: 420)
        .onAppear {
            if case .project(let id) = scope { project = projects.first { $0.id == id } }
            if scope == .upcoming { dueDate = UserTask.dueToday() }
            titleFocused = true
        }
    }

    private func add() {
        guard canAdd else { return }
        let task = UndoStep.perform(String(localized: "New Task"), undoManager: context.undoManager) {
            UserTask.makeNew(titled: title, in: scope, dueDate: dueDate, priority: priority, project: project, context: context)
        }
        guard let task else { return }
        // Saved first, so the task's identity is final before the window keeps it.
        try? context.save()
        created(task)
        dismiss()
    }
}
