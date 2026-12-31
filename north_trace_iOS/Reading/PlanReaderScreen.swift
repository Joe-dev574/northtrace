//
//  PlanReaderScreen.swift
//  north_trace_iOS
//
//  One build plan on iPhone and iPad, read-only (Phase 10c, "Dev on the go"): its stage, its
//  Next step and ship date (Core's `nextAction` and `shipTarget`, worded by Core, so the Mac
//  and the phone agree), its written sections, phases and tasks, and the decisions, issues,
//  notes, release and Constitution it's linked to. The stage and the plan change on the Mac;
//  the phone shows the Next step but never takes it.
//

import Core
import Design
import SwiftUI

struct PlanReaderScreen: View {
    let plan: BuildPlan

    var body: some View {
        let now = Date.now
        let tasks = (plan.tasks ?? []).filter { !$0.isInTrash }.sorted { $0.sortIndex < $1.sortIndex }
        let decisions = (plan.decisions ?? []).filter { !$0.isInTrash }.sorted { $0.decidedAt > $1.decidedAt }
        let issues = (plan.issues ?? []).filter { !$0.isInTrash }.sorted(by: IssueLog.severityThenNewest)
        let notes = (plan.relatedNotes ?? []).filter { !$0.isInTrash }
        List {
            Section {
                Text(plan.title.isEmpty ? String(localized: "Untitled Plan") : plan.title)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                LabeledContent("Stage") {
                    Label(plan.status.displayName, systemImage: plan.status.systemImage)
                }
                if let next = plan.nextAction {
                    LabeledContent("Next", value: next.label.title)
                }
                if let target = plan.shipTarget(now: now) {
                    LabeledContent("Ship Date") {
                        Text(target.title)
                            .foregroundStyle(isOverdue(target) ? AnyShapeStyle(.danger) : AnyShapeStyle(.secondary))
                    }
                }
                ProgressView(value: plan.progress) {
                    Text("Progress")
                } currentValueLabel: {
                    Text(plan.progress, format: .percent.precision(.fractionLength(0)))
                }
                if let project = plan.project {
                    ProjectLink(project: project)
                }
            }

            ForEach(PlanSection.allCases) { section in
                let text = plan.text(for: section)
                if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Section(section.displayName) {
                        MarkdownNoteView(markdown: text)
                    }
                }
            }

            if !plan.sortedPhases.isEmpty {
                Section("Phases") {
                    ForEach(plan.sortedPhases) { phase in
                        PhaseReaderRow(phase: phase)
                    }
                }
            }
            if !tasks.isEmpty {
                Section("Tasks") {
                    ForEach(tasks) { task in
                        Label {
                            Text(task.title)
                                .strikethrough(task.isCompleted)
                                .foregroundStyle(task.isCompleted ? .secondary : .primary)
                        } icon: {
                            Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                        }
                        .accessibilityValue(task.isCompleted ? Text("Done") : Text("Not done"))
                    }
                }
            }
            if !decisions.isEmpty {
                Section("Decisions") {
                    ForEach(decisions) { DecisionLink(decision: $0) }
                }
            }
            if !issues.isEmpty {
                Section("Issues") {
                    ForEach(issues) { IssueLink(issue: $0) }
                }
            }
            if !notes.isEmpty {
                Section("Linked Notes") {
                    ForEach(notes) { NoteLink(note: $0) }
                }
            }
            if plan.release != nil || plan.constitution != nil {
                Section("Linked") {
                    if let release = plan.release, !release.isInTrash {
                        ReleaseLink(release: release)
                    }
                    if let constitution = plan.constitution, !constitution.isInTrash {
                        ConstitutionLink(constitution: constitution)
                    }
                }
            }
            if !plan.learnings.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Section("Learnings") {
                    MarkdownNoteView(markdown: plan.learnings)
                }
            }
        }
        .textSelection(.enabled)
        .navigationTitle("Build Plan")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func isOverdue(_ target: BuildPlan.ShipTarget) -> Bool {
        if case .overdue = target { return true }
        return false
    }
}

/// A phase: its number and title, its status, and its goal.
private struct PhaseReaderRow: View {
    let phase: PlanPhase

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs / 2) {
            Label {
                if let number = phase.number {
                    Text("Phase \(number): \(phase.title)")
                } else {
                    Text(phase.title)
                }
            } icon: {
                Image(systemName: phase.status.systemImage)
            }
            Text(phase.status.displayName)
                .font(.caption)
                .foregroundStyle(.secondary)
            if !phase.goal.isEmpty {
                Text(phase.goal)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
