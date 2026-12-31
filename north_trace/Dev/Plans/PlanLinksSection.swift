//
//  PlanLinksSection.swift
//  north_trace
//
//  Ported from the links and hierarchy parts of Helix 1's Views/Dev/BuildPlanDetailView.swift
//  (Phase 8, file 91): the notes, decisions and issues linked to the plan, the plans above and
//  below it, and the Constitution it follows. Changes from Helix:
//  - Links change through the model (`link` / `unlink`, `setParent`, `follow`), each an undo
//    step. Unlinking a note no longer stamps the note (its words didn't change).
//  - New Decision… and Log Issue… open the New windows, already linked to the plan; nothing
//    is made until Create. Helix made an untitled record at once.
//  - Lists show live items only; issues most severe first. Helix's Attach Note menu had a
//    filter that nothing could type into; it lists the 30 most recently edited notes.
//  - The parent menu leaves out this plan and every plan below it, and the model refuses a
//    loop too (a sync can still merge one; walks stop at it).
//

import Core
import Design
import SwiftData
import SwiftUI

struct PlanLinksSection: View {
    let plan: BuildPlan
    let theme: WorkspaceTheme

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @State private var showsNewDecision = false
    @State private var showsNewIssue = false

    @Query(filter: #Predicate<Note> { $0.deletedAt == nil }, sort: \Note.updatedAt, order: .reverse)
    private var notes: [Note]
    @Query(filter: #Predicate<BuildPlan> { $0.deletedAt == nil }, sort: \BuildPlan.title) private var plans: [BuildPlan]
    @Query(filter: #Predicate<Constitution> { $0.deletedAt == nil }, sort: \Constitution.name)
    private var constitutions: [Constitution]

    var body: some View {
        Section("Related Notes") {
            ForEach(plan.liveRelatedNotes) { note in
                HStack {
                    row(note.title.isEmpty ? String(localized: "Untitled Note") : note.title, systemImage: note.type.icon) {
                        router.open(.note(note.id))
                    }
                    Text(note.updatedAt, format: .relative(presentation: .named))
                        .font(.caption)
                        .foregroundStyle(theme.secondaryText)
                    unlinkButton(String(localized: "Unlink this note from the plan")) {
                        step(String(localized: "Unlink Note")) { plan.unlink(note) }
                    }
                }
            }
            attachNoteMenu
        }

        Section("Decisions") {
            ForEach(plan.liveDecisions) { decision in
                HStack {
                    row(decision.title.isEmpty ? String(localized: "Untitled Decision") : decision.title,
                        systemImage: decision.status.systemImage) { router.open(.decision(decision.id)) }
                    Text(decision.status.displayName)
                        .font(.caption)
                        .foregroundStyle(decision.status.tint(theme))
                }
            }
            Button("New Decision…", systemImage: "plus.circle") { showsNewDecision = true }
                .buttonStyle(.borderless)
        }

        Section {
            ForEach(plan.liveIssues) { issue in
                HStack {
                    row(issue.title.isEmpty ? String(localized: "Untitled Issue") : issue.title,
                        systemImage: issue.status.systemImage) { router.open(.issue(issue.id)) }
                    Text(issue.severity.displayName)
                        .font(.caption)
                        .foregroundStyle(issue.severity.tint(theme))
                }
            }
            Button("Log Issue…", systemImage: "plus.circle") { showsNewIssue = true }
                .buttonStyle(.borderless)
                .id(PlanNextAction.Place.issues)
        } header: {
            Text("Issues")
        }
        .sheet(isPresented: $showsNewDecision) {
            NewDecisionSheet(plan: plan) { router.open(.decision($0.id)) }
        }
        .sheet(isPresented: $showsNewIssue) {
            NewIssueSheet(plan: plan) { router.open(.issue($0.id)) }
        }

        planTree
    }

    // MARK: - Plan tree and Constitution

    private var planTree: some View {
        Section {
            Picker("Part of", selection: Binding(get: { plan.parent }, set: { parent in
                step(String(localized: "Change Parent Plan")) { plan.setParent(parent) }
            })) {
                Text("No Larger Plan").tag(BuildPlan?.none)
                ForEach(plan.parentCandidates(from: plans)) { candidate in
                    Text(candidate.title.isEmpty ? String(localized: "Untitled Plan") : candidate.title)
                        .tag(BuildPlan?.some(candidate))
                }
            }
            if let parent = plan.parent, !parent.isInTrash {
                row(parent.title.isEmpty ? String(localized: "Untitled Plan") : parent.title,
                    systemImage: "arrow.turn.left.up") { router.show(.plan(parent.id)) }
            }
            ForEach(plan.liveChildren) { child in
                HStack {
                    row(child.title.isEmpty ? String(localized: "Untitled Plan") : child.title,
                        systemImage: child.status.systemImage) { router.show(.plan(child.id)) }
                    Text(child.nextAction.map { String(localized: "Next: \($0.label.title)") } ?? child.status.displayName)
                        .font(.caption)
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(1)
                    Text(child.rolledUpProgress, format: .percent.precision(.fractionLength(0)))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(theme.secondaryText)
                }
            }
            Picker("Constitution", selection: Binding(get: { plan.constitution.flatMap { $0.isInTrash ? nil : $0 } }, set: { constitution in
                step(String(localized: "Change Constitution")) { plan.follow(constitution) }
            })) {
                Text("Default").tag(Constitution?.none)
                ForEach(constitutions.filter { !$0.isDefault }) { constitution in
                    Text(constitution.name).tag(Constitution?.some(constitution))
                }
            }
        } header: {
            HStack {
                Text("Plan Tree")
                Spacer()
                if plan.isEpic {
                    Text("\(plan.rolledUpProgress, format: .percent.precision(.fractionLength(0))) overall")
                        .monospacedDigit()
                }
            }
        } footer: {
            Text("A large plan can hold smaller ones: set this plan's larger plan here, and its progress counts toward it. The Constitution holds the rules a coding agent follows for this plan.")
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
        }
    }

    // MARK: - Pieces

    private var attachNoteMenu: some View {
        Menu("Attach a Note", systemImage: "plus.circle") {
            let attached = Set(plan.liveRelatedNotes.map(\.id))
            let candidates = notes.lazy.filter { !attached.contains($0.id) }.prefix(30)
            if candidates.isEmpty {
                Text("Every note is already attached")
            }
            ForEach(Array(candidates)) { note in
                Button(note.title.isEmpty ? String(localized: "Untitled Note") : note.title, systemImage: note.type.icon) {
                    step(String(localized: "Attach Note")) { plan.link(note) }
                }
            }
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Attach a recent note as supporting material")
    }

    private func row(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label { Text(title).lineLimit(1) } icon: { Image(systemName: systemImage) }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func unlinkButton(_ help: String, action: @escaping () -> Void) -> some View {
        Button("Unlink", systemImage: "minus.circle", action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help(help)
    }

    private func step(_ name: String, _ change: () -> Void) {
        UndoStep.perform(name, undoManager: context.undoManager, change)
    }
}
