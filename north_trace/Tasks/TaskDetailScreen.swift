//
//  TaskDetailScreen.swift
//  north_trace
//
//  Ported from Helix 1's TaskDetailView.swift (Phase 6, file 76): one task's screen, its title,
//  completion, priority, due date, flag, project, folder, tags, details and linked notes.
//  Changes from Helix:
//  - Every field changes through the model, so each edit is stamped once and is an undo step:
//    `rename`, `setDetails`, `setDueDate`, `setFlagged`, `assign`, `file`, `complete` /
//    `reopen`, tags through `TagPicker`. Helix bound its fields to the task and, in seven
//    `.onChange` handlers, set `updatedAt` and pushed the task to Reminders on every keystroke
//    of the title and details.
//  - One screen per task: the detail column gives it an `.id` of the task's, so typing never
//    lands in the task that was open before.
//  - The due date is the typed-date field (`DueDateField`); Helix's "Add Due Date" picked 9 am
//    tomorrow and force-unwrapped the date arithmetic.
//  - Folders come from `Folder.choices` (the task's project's folders, with nested paths);
//    Helix listed every folder, trashed ones included.
//  - Move to Trash (undoable) instead of a Delete Task button that deleted for good.
//  - Linked notes are listed and open the note (Helix's screen didn't show them).
//  - Add to Calendar (Phase 10d) works the same way, for the NorthTrace calendar.
//  - Send to Reminders is a toggle the person chooses (file 77, decision 9B6D0BA6); its footer
//    says when sync is off on this Mac or can't reach Reminders. Helix sent every task.
//  Dropped: Calendar sync (after the first release) and the Helix Capture toggle (Capture is
//  its own model).
//

import Core
import Design
import SwiftData
import SwiftUI

struct TaskDetailScreen: View {
    let task: UserTask

    @Environment(AppRouter.self) private var router
    @Environment(RemindersSync.self) private var reminders
    @Environment(CalendarSync.self) private var calendar
    @Environment(\.modelContext) private var context
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil && !$0.isArchived }, sort: \Project.title)
    private var projects: [Project]
    @Query(filter: #Predicate<Folder> { $0.deletedAt == nil }) private var folders: [Folder]

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        Form {
            Section {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Button { toggleCompletion() } label: {
                        Label(task.isCompleted ? "Reopen" : "Complete",
                              systemImage: task.isCompleted ? "checkmark.circle.fill" : "circle")
                            .labelStyle(.iconOnly)
                            .font(.title2)
                            .foregroundStyle(task.isCompleted ? AnyShapeStyle(.tint) : AnyShapeStyle(task.priority.tint(theme)))
                    }
                    .buttonStyle(.plain)
                    .help(task.isCompleted ? "Reopen" : "Complete")
                    TextField("Title", text: Binding(get: { task.title }, set: { task.rename(to: $0) }),
                              prompt: Text("Untitled Task"), axis: .vertical)
                        .font(.title3.weight(.semibold))
                        .textFieldStyle(.plain)
                }
            }

            Section("When") {
                Picker("Priority", selection: Binding(get: { task.priority }, set: { priority in
                    step(String(localized: "Change Priority")) { task.priority = priority }
                })) {
                    ForEach(TaskPriority.allCases) { priority in
                        Text(priority.displayName).tag(priority)
                    }
                }
                LabeledContent("Due") {
                    DueDateField(date: Binding(get: { task.dueDate }, set: { date in
                        step(String(localized: "Change Due Date")) { task.setDueDate(date) }
                    }))
                }
                Toggle(isOn: Binding(get: { task.isFlagged }, set: { flagged in
                    step(flagged ? String(localized: "Flag") : String(localized: "Remove Flag")) { task.setFlagged(flagged) }
                })) {
                    Label("Flagged", systemImage: "flag")
                }
            }

            Section("Where") {
                Picker("Project", selection: Binding(get: { task.project }, set: { project in
                    step(String(localized: "Move to Project")) { task.assign(to: project) }
                })) {
                    Text("None").tag(Project?.none)
                    ForEach(projectChoices) { project in
                        Text(project.title).tag(Project?.some(project))
                    }
                }
                Picker("Folder", selection: Binding(get: { task.folder }, set: { folder in
                    step(String(localized: "Move to Folder")) { task.file(in: folder) }
                })) {
                    Text("None").tag(Folder?.none)
                    ForEach(Folder.choices(forNoteIn: task.project, current: task.folder, among: folders)) { folder in
                        Text(folder.pathName).tag(Folder?.some(folder))
                    }
                }
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    if !task.liveTags.isEmpty { TagChips(tags: task.liveTags) }
                    TagPicker(item: task)
                }
            }

            Section {
                Toggle(isOn: Binding(get: { task.sendsToReminders }, set: { sends in
                    step(sends ? String(localized: "Send to Reminders") : String(localized: "Keep Out of Reminders")) {
                        task.setSendsToReminders(sends)
                    }
                })) {
                    Label("Send to Reminders", systemImage: "checklist")
                }
            } footer: {
                Text(remindersFooter)
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
            }

            Section {
                Toggle(isOn: Binding(get: { task.sendsToCalendar }, set: { adds in
                    step(adds ? String(localized: "Add to Calendar") : String(localized: "Remove from Calendar")) {
                        task.setSendsToCalendar(adds)
                    }
                })) {
                    Label("Add to Calendar", systemImage: "calendar.badge.plus")
                }
            } footer: {
                Text(calendarFooter)
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
            }

            Section("Details") {
                TextEditor(text: Binding(get: { task.details ?? "" }, set: { task.setDetails($0) }))
                    .frame(minHeight: 100)
                    .scrollContentBackground(.hidden)
                    .accessibilityLabel(Text("Details"))
            }

            let notes = (task.linkedNotes ?? []).filter { !$0.isInTrash }
            if !notes.isEmpty {
                Section("Linked Notes") {
                    ForEach(notes) { note in
                        Button { router.open(.note(note.id)) } label: {
                            Label(note.title.isEmpty ? String(localized: "Untitled Note") : note.title,
                                  systemImage: note.type.icon)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Section {
                Button("Move to Trash", systemImage: "trash", role: .destructive) {
                    router.show(nil)
                    step(String(localized: "Move to Trash")) { task.moveToTrash() }
                }
            } footer: {
                Text("Created \(task.createdAt, format: .dateTime.day().month().year())")
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .navigationTitle(task.title.isEmpty ? String(localized: "Untitled Task") : task.title)
    }

    /// What Send to Reminders does here, given how sync stands on this Mac.
    private var remindersFooter: String {
        switch reminders.status {
        case .on, .askingForAccess:
            String(localized: "The task appears in the NorthTrace list in Reminders, on all your devices. Ticking it off there completes it here.")
        case .off:
            String(localized: "Reminders sync is off on this Mac, so the task waits here until it's turned on.")
        case .denied:
            String(localized: "NorthTrace can't reach Reminders. Allow it in System Settings ▸ Privacy & Security ▸ Reminders.")
        case .unavailable:
            String(localized: "macOS's Reminders service didn't respond. Quit and reopen NorthTrace, then try again.")
        }
    }

    /// What Add to Calendar does here, given how Calendar stands on this Mac.
    private var calendarFooter: String {
        switch calendar.status {
        case .on, .askingForAccess:
            task.dueDate == nil
                ? String(localized: "Give the task a due date to see it in Calendar.")
                : String(localized: "The task appears at its due date in the NorthTrace calendar. Moving the event there moves the due date here.")
        case .off:
            String(localized: "Calendar is off on this Mac (Settings ▸ Calendar), so the task waits here until it's turned on.")
        case .denied:
            String(localized: "NorthTrace can't reach Calendar. Allow it in System Settings ▸ Privacy & Security ▸ Calendars.")
        case .unavailable:
            String(localized: "macOS's Calendar service didn't respond. Quit and reopen NorthTrace, then try again.")
        }
    }

    /// The live, unarchived projects, plus the task's own if it's archived, so the picker
    /// always shows its value.
    private var projectChoices: [Project] {
        guard let current = task.project, !projects.contains(where: { $0 === current }) else { return projects }
        return projects + [current]
    }

    private func toggleCompletion() {
        withAnimation(.easeInOut(duration: 0.2)) {
            if task.isCompleted {
                step(String(localized: "Reopen Task")) { task.reopen() }
            } else {
                step(String(localized: "Complete Task")) { task.complete() }
            }
        }
    }

    private func step(_ name: String, _ change: () -> Void) {
        UndoStep.perform(name, undoManager: context.undoManager, change)
    }
}
