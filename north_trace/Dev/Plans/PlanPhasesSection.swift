//
//  PlanPhasesSection.swift
//  north_trace
//
//  New in NorthTrace (Phase 8, file 91; decision F46BF1A1): the plan's phases, its blueprint.
//  Each phase has a name, a short spec (its Goal and its own Done when) and a checkpoint. A
//  phase starts only when its spec is written and the phases before it are done, and it's
//  finished only when its Done-when items are ticked (`- [x]`) and its tasks are done. The
//  gates are Core's (`startBlock(for:)`, `checkpoint`); this screen explains them and offers
//  only what they allow. Tasks are put in a phase from the Tasks section.
//

import Core
import Design
import SwiftData
import SwiftUI

struct PlanPhasesSection: View {
    let plan: BuildPlan
    let theme: WorkspaceTheme
    /// Phases shown open; the screen opens one when the Next button goes to it.
    @Binding var expanded: Set<UUID>

    @Environment(\.modelContext) private var context
    @State private var newPhase = ""

    var body: some View {
        Section {
            ForEach(plan.sortedPhases) { phase in
                PhaseRow(plan: plan, phase: phase, theme: theme, isExpanded: Binding(
                    get: { expanded.contains(phase.id) },
                    set: { open in if open { expanded.insert(phase.id) } else { expanded.remove(phase.id) } }
                ))
                .id(PlanNextAction.Place.phase(phase.id))
            }
            TextField("Add a Phase", text: $newPhase, prompt: Text("Name the next phase, then press Return"))
                .onSubmit(addPhase)
        } header: {
            Text("Phases")
        } footer: {
            Text("Build the plan phase by phase. Write a phase's goal and Done when before starting it; tick its Done-when lines with - [x] and finish its tasks to complete it.")
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
        }
    }

    private func addPhase() {
        let made = UndoStep.perform(String(localized: "Add Phase"), undoManager: context.undoManager) {
            plan.makePhase(titled: newPhase, context: context)
        }
        if let made {
            expanded.insert(made.id)
            newPhase = ""
        }
    }
}

/// One phase: its status and name, then (open) its spec and checkpoint.
private struct PhaseRow: View {
    let plan: BuildPlan
    let phase: PlanPhase
    let theme: WorkspaceTheme
    @Binding var isExpanded: Bool

    @Environment(\.modelContext) private var context

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            TextField("Goal", text: Binding(get: { phase.goal }, set: { phase.setGoal($0) }),
                      prompt: Text("What this phase delivers, in plain words"), axis: .vertical)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Done When")
                    .font(.callout.weight(.medium))
                PlanMarkdownField(text: Binding(get: { phase.doneWhen }, set: { phase.setDoneWhen($0) }),
                                  placeholder: String(localized: "- One line for each thing that must be true"),
                                  minHeight: 60)
            }
            checkpoint
        } label: {
            HStack(spacing: Spacing.sm) {
                Image(systemName: phase.status.systemImage)
                    .foregroundStyle(phase.status == .upcoming ? theme.secondaryTextColor : theme.tint)
                    .accessibilityLabel(phase.status.displayName)
                Text("Phase \(phase.number ?? 0)")
                    .foregroundStyle(theme.secondaryText)
                    .monospacedDigit()
                TextField("Name", text: Binding(get: { phase.title }, set: { phase.rename(to: $0) }),
                          prompt: Text("Untitled Phase"))
                    .textFieldStyle(.plain)
                    .fontWeight(.medium)
                actionButton
                menu
            }
        }
    }

    // MARK: - Start, finish, reopen

    @ViewBuilder
    private var actionButton: some View {
        switch phase.status {
        case .upcoming:
            let block = plan.startBlock(for: phase)
            Button("Start") { step(String(localized: "Start Phase")) { plan.startPhase(phase) } }
                .disabled(block != nil)
                .help(block.map(Self.explanation) ?? String(localized: "Start building this phase"))
        case .current:
            Button("Finish") { step(String(localized: "Finish Phase")) { plan.completePhase(phase) } }
                .disabled(!phase.checkpoint.isClear)
                .help(phase.checkpoint.isClear
                      ? String(localized: "Mark this phase done")
                      : String(localized: "Tick every Done-when line and finish the phase's tasks first"))
        case .done:
            Button("Reopen") { step(String(localized: "Reopen Phase")) { plan.reopenPhase(phase) } }
                .disabled(plan.currentPhase != nil)
                .help(plan.currentPhase == nil
                      ? String(localized: "Work turned up after its checkpoint")
                      : String(localized: "Finish the current phase first"))
        }
    }

    private static func explanation(_ block: BuildPlan.PhaseStartBlock) -> String {
        switch block {
        case .missingSpec: String(localized: "Write the phase's goal and Done when first")
        case .anotherPhaseIsCurrent: String(localized: "Finish the current phase first")
        case .earlierPhaseNotDone: String(localized: "Finish the earlier phases first")
        case .notUpcoming: String(localized: "This phase has already started")
        }
    }

    private var menu: some View {
        Menu {
            Button("Move Earlier", systemImage: "arrow.up") {
                step(String(localized: "Move Phase")) { plan.movePhase(phase, by: -1) }
            }
            .disabled(!plan.canMovePhase(phase, by: -1))
            Button("Move Later", systemImage: "arrow.down") {
                step(String(localized: "Move Phase")) { plan.movePhase(phase, by: 1) }
            }
            .disabled(!plan.canMovePhase(phase, by: 1))
            Divider()
            Button("Remove Phase", systemImage: "trash", role: .destructive) {
                step(String(localized: "Remove Phase")) { plan.removePhase(phase) }
            }
        } label: {
            Label("Phase Actions", systemImage: "ellipsis.circle")
                .labelStyle(.iconOnly)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Move or remove this phase. Its tasks stay in the plan.")
    }

    // MARK: - Checkpoint

    @ViewBuilder
    private var checkpoint: some View {
        let check = phase.checkpoint
        if phase.status != .done {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                if !check.hasSpec {
                    Label("Write the goal and Done when to start this phase.", systemImage: "square.dashed")
                }
                if check.openCriteria > 0 {
                    Label("\(check.openCriteria) Done-when lines to tick", systemImage: "checklist.unchecked")
                }
                if check.openTasks > 0 {
                    Label("\(check.openTasks) tasks to finish", systemImage: "circle")
                }
                if check.isClear && phase.status == .current {
                    Label("Checkpoint clear: finish the phase.", systemImage: "checkmark.seal")
                        .foregroundStyle(theme.tint)
                }
            }
            .font(.callout)
            .foregroundStyle(theme.secondaryText)
        } else if let done = phase.completedAt {
            Text("Done \(done, format: .dateTime.day().month(.abbreviated).year())")
                .font(.callout)
                .foregroundStyle(theme.secondaryText)
        }
    }

    private func step(_ name: String, _ change: () -> Void) {
        UndoStep.perform(name, undoManager: context.undoManager, change)
    }
}
