//
//  NoteInspector+Sections.swift
//  north_trace
//
//  Ported from Helix 1's NoteInspectorView.swift (Phase 5, file 66; split): what's linked to
//  the note. Changes from Helix:
//  - Tasks: "Reminders" in Helix, because its tasks synced to Reminders. They're the note's
//    linked tasks (`liveLinkedTasks`), made with `Note.makeTask(titled:)` (linked both ways and
//    in the note's project), ticked with `complete` / `reopen`, and taken off with Unlink or
//    Move to Trash, each one named undo step. Helix found them by filtering every task in the
//    store, and its add form lived in the parent screen's state.
//  - Linked plans open the plan (Helix's rows couldn't navigate), and leave out the Trash.
//  - Backlinks are a live query for notes whose body holds this note's link by id
//    (`northtrace://note/<id>`), the same rule as `Note.backlinks(in:)`. Helix matched
//    `[[title]]` with a regular expression over every note, decoding each one, on a debounce,
//    so renaming a note lost its backlinks. Rows open the note through the router; Helix
//    posted a notification with the id in `userInfo`.
//  - Plans, issues and decisions that link to the note with `[[` (by id, in their Markdown
//    sections) are listed after the notes, from Core's `DevBacklinks` (Phase 8). Helix scanned
//    Dev bodies for `[[title]]`, so a rename lost them too.
//

import Core
import Design
import SwiftData
import SwiftUI

// MARK: - Tasks

struct NoteTasksSection: View {
    let note: Note
    let theme: WorkspaceTheme

    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @State private var isAdding = false
    @State private var newTitle = ""
    @FocusState private var titleFocused: Bool

    var body: some View {
        Section {
            let tasks = note.liveLinkedTasks
            if tasks.isEmpty && !isAdding {
                Text("No tasks yet. Add one with +, and it's linked to this note and its project.")
                    .font(.callout)
                    .foregroundStyle(theme.secondaryText)
            }
            ForEach(tasks) { task in
                row(task)
            }
            if isAdding {
                addRow
            }
        } header: {
            InspectorHeader(title: String(localized: "Tasks"), count: note.liveLinkedTasks.count) {
                Button {
                    newTitle = ""
                    isAdding = true
                    titleFocused = true
                } label: {
                    Label("Add Task", systemImage: "plus.circle.fill")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
                .help("Add Task")
            }
        }
    }

    private func row(_ task: UserTask) -> some View {
        HStack(spacing: Spacing.sm) {
            Button {
                step(task.isCompleted ? String(localized: "Reopen Task") : String(localized: "Complete Task")) {
                    if task.isCompleted { task.reopen() } else { task.complete() }
                }
            } label: {
                Label(task.isCompleted ? "Reopen Task" : "Complete Task",
                      systemImage: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(task.isCompleted ? AnyShapeStyle(.tint) : AnyShapeStyle(theme.secondaryText))
            }
            .buttonStyle(.plain)

            Button { router.open(.task(task.id)) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.title)
                        .font(.callout)
                        .strikethrough(task.isCompleted)
                        .foregroundStyle(task.isCompleted ? theme.secondaryText : theme.primaryText)
                    if let due = task.dueDate {
                        Text(due, format: .dateTime.day().month().year())
                            .font(.caption)
                            .foregroundStyle(task.isOverdue() ? AnyShapeStyle(Color.attention) : AnyShapeStyle(theme.secondaryText))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .accessibilityElement(children: .contain)
        .contextMenu {
            Button("Unlink from Note", systemImage: "link.badge.minus") {
                step(String(localized: "Unlink Task")) { task.unlink(note) }
            }
            Divider()
            Button("Move to Trash", systemImage: "trash", role: .destructive) {
                step(String(localized: "Move to Trash")) { task.moveToTrash() }
            }
        }
    }

    private var addRow: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            TextField("Task title", text: $newTitle)
                .textFieldStyle(.roundedBorder)
                .focused($titleFocused)
                .onSubmit(add)
            HStack {
                Button("Cancel", role: .cancel) { isAdding = false }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Add", action: add)
                    .disabled(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func add() {
        let made = step(String(localized: "Add Task")) { note.makeTask(titled: newTitle) }
        guard made != nil else { return }
        newTitle = ""
        isAdding = false
    }

    @discardableResult
    private func step<Result>(_ name: String, _ change: () -> Result) -> Result {
        UndoStep.perform(name, undoManager: context.undoManager, change)
    }
}

// MARK: - Linked plans

/// Build plans that keep this note as supporting material. Shown only when there are some:
/// notes are attached from the plan's side.
struct NoteLinkedPlansSection: View {
    let note: Note
    let theme: WorkspaceTheme

    @Environment(AppRouter.self) private var router

    var body: some View {
        let plans = note.liveLinkedPlans
        if !plans.isEmpty {
            Section {
                ForEach(plans) { plan in
                    Button { router.open(.plan(plan.id)) } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(plan.title.isEmpty ? String(localized: "Untitled Plan") : plan.title)
                                    .font(.callout.weight(.medium))
                                    .foregroundStyle(theme.primaryText)
                                Text("\(plan.status.displayName) · \(plan.rolledUpProgress.formatted(.percent.precision(.fractionLength(0)))) complete")
                                    .font(.caption)
                                    .foregroundStyle(theme.secondaryText)
                            }
                        } icon: {
                            Image(systemName: plan.status.systemImage).foregroundStyle(.tint)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                InspectorHeader(title: String(localized: "Linked Plans"), count: plans.count)
            }
        }
    }
}

// MARK: - Backlinks

struct NoteBacklinksSection: View {
    let noteID: UUID
    let theme: WorkspaceTheme

    @Environment(AppRouter.self) private var router
    @Query private var linking: [Note]
    // Dev items are few; which of them link here is worked out in memory (`DevBacklinks`).
    @Query(filter: #Predicate<BuildPlan> { $0.deletedAt == nil }) private var plans: [BuildPlan]
    @Query(filter: #Predicate<IssueLog> { $0.deletedAt == nil }) private var issues: [IssueLog]
    @Query(filter: #Predicate<Decision> { $0.deletedAt == nil }) private var decisions: [Decision]

    /// The query is built once per note: the inspector gives the section an `.id` of the
    /// note's, so another note gets a new query.
    init(noteID: UUID, theme: WorkspaceTheme) {
        self.noteID = noteID
        self.theme = theme
        let link = SyncResolver.link(toNote: noteID)?.absoluteString ?? ""
        // An empty link would match every note.
        let hasLink = !link.isEmpty
        _linking = Query(
            filter: #Predicate<Note> { hasLink && $0.deletedAt == nil && $0.id != noteID && $0.content.contains(link) },
            sort: \Note.updatedAt, order: .reverse)
    }

    var body: some View {
        let devItems = DevBacklinks.items(linkingTo: noteID, plans: plans, issues: issues, decisions: decisions)
        Section {
            if linking.isEmpty && devItems.isEmpty {
                Text("Nothing links here yet. Type [[ in another note, or in a plan, issue or decision, and choose this note to link to it.")
                    .font(.callout)
                    .foregroundStyle(theme.secondaryText)
            } else {
                ForEach(linking) { other in
                    Button { router.open(.note(other.id)) } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(other.title.isEmpty ? String(localized: "Untitled Note") : other.title)
                                    .font(.callout.weight(.medium))
                                    .foregroundStyle(theme.primaryText)
                                Text(other.updatedAt, format: .relative(presentation: .named))
                                    .font(.caption)
                                    .foregroundStyle(theme.secondaryText)
                            }
                        } icon: {
                            Image(systemName: other.type.icon).foregroundStyle(.tint)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
                ForEach(devItems) { item in
                    Button { router.open(item.target) } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title.isEmpty ? String(localized: "Untitled") : item.title)
                                    .font(.callout.weight(.medium))
                                    .foregroundStyle(theme.primaryText)
                                Text(item.updatedAt, format: .relative(presentation: .named))
                                    .font(.caption)
                                    .foregroundStyle(theme.secondaryText)
                            }
                        } icon: {
                            Image(systemName: item.systemImage).foregroundStyle(.tint)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        } header: {
            InspectorHeader(title: String(localized: "Backlinks"), count: linking.count + devItems.count)
        }
    }
}
