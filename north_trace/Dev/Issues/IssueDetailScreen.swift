//
//  IssueDetailScreen.swift
//  north_trace
//
//  Ported from Helix 1's Views/Dev/IssueDetailView.swift (Phase 8, file 88): one issue's
//  screen: its title, status, severity, age, notes, resolution and links. Changes from Helix:
//  - Every field changes through the model (`rename`, `setStatus` / `resolve`, `severity`,
//    `setNotes`, `setResolution`, `setTechDebt`, `link(to:)`, `link(decision:)`, `assign`), so
//    each edit is stamped and the pickers are named undo steps. Helix bound its fields to the
//    model and set `resolvedAt` by hand in the status menu.
//  - It can be put in a project (Helix only linked plans and decisions).
//  - The notes and resolution are the Markdown editor (`GrowingMarkdownTextView`, file 71):
//    live styling and `[[` links to notes by id. Helix's editor linked by title.
//  - Pickers list live plans and decisions only; Helix listed trashed ones too.
//  - The age is "Open 5 days" / "Resolved Nov 20", worded here from Core's facts.
//  - Move to Trash, undoable, instead of Delete Issue… with a confirmation (file 96 reworks Dev
//    deletion).
//

import Core
import Design
import Editor
import SwiftData
import SwiftUI

struct IssueDetailScreen: View {
    let issue: IssueLog

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @State private var showsResolution = false
    @State private var trashing: DevTrashRequest?

    @Query(filter: #Predicate<BuildPlan> { $0.deletedAt == nil }, sort: \BuildPlan.title) private var plans: [BuildPlan]
    @Query(filter: #Predicate<Decision> { $0.deletedAt == nil }, sort: \Decision.decidedAt, order: .reverse)
    private var decisions: [Decision]
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil && !$0.isArchived }, sort: \Project.title)
    private var projects: [Project]

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        Form {
            Section {
                TextField("Title", text: Binding(get: { issue.title }, set: { issue.rename(to: $0) }),
                          prompt: Text("Untitled Issue"), axis: .vertical)
                    .font(.title3.weight(.semibold))
                    .textFieldStyle(.plain)
                HStack(spacing: Spacing.md) {
                    Picker("Status", selection: Binding(get: { issue.status }, set: { status in
                        if status == .resolved { showsResolution = true }
                        step(String(localized: "Change Status")) { issue.setStatus(status) }
                    })) {
                        ForEach(IssueStatus.allCases) { status in
                            Label(status.displayName, systemImage: status.systemImage).tag(status)
                        }
                    }
                    .fixedSize()
                    Picker("Severity", selection: Binding(get: { issue.severity }, set: { level in
                        step(String(localized: "Change Severity")) { issue.severity = level }
                    })) {
                        ForEach(IssueSeverity.allCases) { level in
                            Label(level.displayName, systemImage: level.systemImage).tag(level)
                        }
                    }
                    .fixedSize()
                    Spacer()
                    age(theme)
                }
            }

            Section("Notes") {
                markdown(Binding(get: { issue.notes }, set: { issue.setNotes($0) }), minHeight: 160)
            }

            if issue.status == .resolved || showsResolution || !issue.resolution.isEmpty {
                Section("Resolution") {
                    markdown(Binding(get: { issue.resolution }, set: { issue.setResolution($0) }), minHeight: 100)
                }
            }

            Section("Links") {
                Toggle(isOn: Binding(get: { issue.isTechDebt }, set: { flagged in
                    step(flagged ? String(localized: "Mark as Tech Debt") : String(localized: "Not Tech Debt")) {
                        issue.setTechDebt(flagged)
                    }
                })) {
                    Label("Tech Debt", systemImage: "exclamationmark.triangle")
                }
                Picker("Project", selection: Binding(get: { issue.project }, set: { project in
                    step(String(localized: "Move to Project")) { issue.assign(to: project) }
                })) {
                    Text("None").tag(Project?.none)
                    ForEach(projects) { Text($0.title).tag(Project?.some($0)) }
                }
                Picker("Found During Plan", selection: Binding(get: { issue.plan }, set: { plan in
                    step(String(localized: "Link Plan")) { issue.link(to: plan) }
                })) {
                    Text("None").tag(BuildPlan?.none)
                    ForEach(plans) { Text($0.title.isEmpty ? String(localized: "Untitled Plan") : $0.title).tag(BuildPlan?.some($0)) }
                }
                Picker("Resolved by Decision", selection: Binding(get: { issue.decision }, set: { decision in
                    step(String(localized: "Link Decision")) { issue.link(decision: decision) }
                })) {
                    Text("None").tag(Decision?.none)
                    ForEach(decisions) { Text($0.title.isEmpty ? String(localized: "Untitled Decision") : $0.title).tag(Decision?.some($0)) }
                }
            }

            Section {
                Button("Move to Trash…", systemImage: "trash", role: .destructive) {
                    trashing = DevTrashRequest(issue)
                }
            } footer: {
                Text("Logged \(issue.createdAt, format: .dateTime.day().month().year())")
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
            }
        }
        .formStyle(.grouped)
        .devTrashConfirmation($trashing)
        .scrollContentBackground(.hidden)
        .navigationTitle(issue.title.isEmpty ? String(localized: "Untitled Issue") : issue.title)
    }

    @ViewBuilder
    private func age(_ theme: WorkspaceTheme) -> some View {
        Group {
            if issue.status == .resolved, let resolved = issue.resolvedAt {
                Text("Resolved \(resolved, format: .dateTime.month(.abbreviated).day())")
            } else {
                Text("Open \(issue.daysOpen()) days")
            }
        }
        .font(.callout)
        .foregroundStyle(theme.secondaryText)
    }

    private func markdown(_ text: Binding<String>, minHeight: CGFloat) -> some View {
        GrowingMarkdownTextView(text: text, minHeight: minHeight, maxHeight: 520,
                                openLink: { router.openNoteLink($0) },
                                suggestNotes: { Note.linkSuggestions(for: $0, in: context) })
    }

    private func step(_ name: String, _ change: () -> Void) {
        UndoStep.perform(name, undoManager: context.undoManager, change)
    }
}
