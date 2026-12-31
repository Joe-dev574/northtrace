//
//  PlanTasksSection.swift
//  north_trace
//
//  Ported from the tasks part of Helix 1's Views/Dev/BuildPlanDetailView.swift (its
//  `tasksSection` and `DevTaskRow`; Phase 8, file 91): the plan's own tasks, open ones first.
//  Changes from Helix:
//  - Ticking, renaming and the tech-debt flag go through the model (`toggleCompletion`,
//    `rename`, `setTechDebt`), each stamped and an undo step; a promoted task follows.
//  - Make Full Task creates a task in the plan's project (`promoteToNewTask`), linked by a real
//    relationship, so Helix's orphan sweep at every visit is gone. It isn't sent to Apple
//    Reminders by itself (decision 9B6D0BA6): turn that on in the task's own screen.
//  - A task can be put in a phase (decision F46BF1A1); the row shows which.
//  - The add field is always there, instead of a + button that showed it.
//  - The progress line is worded with plural forms; Move to Trash, undoable, from the row's menu.
//

import Core
import Design
import SwiftData
import SwiftUI

struct PlanTasksSection: View {
    let plan: BuildPlan
    let theme: WorkspaceTheme

    @Environment(\.modelContext) private var context
    @State private var newTask = ""

    var body: some View {
        Section {
            if let progress {
                Label(progress, systemImage: "flag.checkered")
                    .foregroundStyle(plan.status.tint(theme))
            }
            ForEach(plan.sortedTasks) { task in
                DevTaskRow(plan: plan, task: task, theme: theme)
            }
            TextField("Add a Task", text: $newTask, prompt: Text("Add a task, then press Return"))
                .onSubmit(addTask)
                .id(PlanNextAction.Place.tasks)
        } header: {
            Text("Tasks")
        } footer: {
            Text("Need a due date or a reminder? Choose Make Full Task: it appears in Today and your task lists, and stays ticked in step with this one.")
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
        }
    }

    /// "3 tasks left: finish them, then move to Hardening" while building; the checklist count
    /// while hardening.
    private var progress: String? {
        let open = plan.openTaskCount
        switch plan.status {
        case .building where open > 0:
            return String(localized: "\(open) tasks left: finish them, then move to Hardening.")
        case .hardening:
            if let check = plan.hardeningProgress, check.done < check.total {
                return String(localized: "Hardening checklist \(check.done) of \(check.total): tick it off, then ship.")
            }
            return open > 0 ? String(localized: "\(open) tasks left before shipping.") : nil
        default:
            return nil
        }
    }

    private func addTask() {
        let made = UndoStep.perform(String(localized: "Add Task"), undoManager: context.undoManager) {
            plan.makeTask(titled: newTask, in: plan.currentPhase, context: context)
        }
        if made != nil { newTask = "" }
    }
}

/// One plan task: its tick box, name, phase, tech-debt flag and link to a full task.
private struct DevTaskRow: View {
    let plan: BuildPlan
    let task: DevTask
    let theme: WorkspaceTheme

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Button {
                step(task.isCompleted ? String(localized: "Reopen Task") : String(localized: "Complete Task")) {
                    task.toggleCompletion()
                }
            } label: {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(task.isCompleted ? theme.tint : theme.secondaryTextColor)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(task.isCompleted ? "Mark as not done" : "Mark as done")

            TextField("Task", text: Binding(get: { task.title }, set: { task.rename(to: $0) }), prompt: Text("Untitled Task"))
                .textFieldStyle(.plain)
                .strikethrough(task.isCompleted, color: theme.secondaryTextColor)
                .foregroundStyle(task.isCompleted ? theme.secondaryText : theme.primaryText)

            if let number = task.phase.flatMap({ $0.isInTrash ? nil : $0.number }) {
                Text("Phase \(number)")
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
            }
            if task.isTechDebt {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.attention)
                    .accessibilityLabel("Tech debt")
                    .help("Tech debt")
            }
            if let full = task.livePromotedTask {
                Button("Open Full Task", systemImage: "arrow.up.right.circle.fill") {
                    router.open(.task(full.id))
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(theme.tint)
                .help("Open the full task made from this one")
            } else {
                Button("Make Full Task", systemImage: "arrow.up.right.circle", action: promote)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .foregroundStyle(theme.secondaryText)
                    .help("Make a full task from this one, with a due date and a place in Today")
            }
        }
        .contextMenu { menu }
    }

    @ViewBuilder
    private var menu: some View {
        if let full = task.livePromotedTask {
            Button("Open Full Task", systemImage: "arrow.up.right.circle") { router.open(.task(full.id)) }
        } else {
            Button("Make Full Task", systemImage: "arrow.up.right.circle", action: promote)
        }
        if !plan.sortedPhases.isEmpty {
            Menu("Phase") {
                Button("No Phase") { step(String(localized: "Change Phase")) { task.phase?.removeTask(task) } }
                ForEach(plan.sortedPhases) { phase in
                    Button("Phase \(phase.number ?? 0): \(phase.title)") {
                        step(String(localized: "Change Phase")) { phase.addTask(task) }
                    }
                }
            }
        }
        Toggle("Tech Debt", systemImage: "exclamationmark.triangle", isOn: Binding(get: { task.isTechDebt }, set: { flagged in
            step(String(localized: "Change Tech Debt")) { task.setTechDebt(flagged) }
        }))
        Divider()
        Button("Move to Trash", systemImage: "trash", role: .destructive) {
            step(String(localized: "Move to Trash")) { task.moveToTrash() }
        }
    }

    private func promote() {
        let made = UndoStep.perform(String(localized: "Make Full Task"), undoManager: context.undoManager) {
            task.promoteToNewTask(context: context)
        }
        // Saved first, so the new task's identity is final before it can be opened.
        if made != nil { try? context.save() }
    }

    private func step(_ name: String, _ change: () -> Void) {
        UndoStep.perform(name, undoManager: context.undoManager, change)
    }
}
