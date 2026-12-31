//
//  DecisionDetailScreen.swift
//  north_trace
//
//  Ported from Helix 1's Views/Dev/DecisionDetailView.swift (Phase 8, file 89): one decision's
//  screen: what was decided, its status, why, what else was considered, what it replaced or was
//  replaced by, the issues it resolves and the plan it came from. Changes from Helix:
//  - Status changes go through the model: In effect (`reinstate`), Replaced by ▸ a decision
//    (`replace(with:)`, linking both), Withdrawn (`withdraw`). Helix set "Superseded" with
//    nothing to say what replaced it; the replacement was written in prose.
//  - Every edit is stamped and each change is a named undo step (`rename`, `setRationale`,
//    `setAlternatives`, `link(to:)`, `IssueLog.link(decision:)`); Helix bound the fields.
//  - Why and Alternatives are the Markdown editor (file 71), with `[[` links to notes by id.
//  - Pickers and the Link Issue menu list live items only; Helix listed trashed ones.
//  - Move to Trash, undoable (Dev deletion is file 96).
//

import Core
import Design
import Editor
import SwiftData
import SwiftUI

struct DecisionDetailScreen: View {
    let decision: Decision

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @State private var trashing: DevTrashRequest?

    @Query(filter: #Predicate<BuildPlan> { $0.deletedAt == nil }, sort: \BuildPlan.title) private var plans: [BuildPlan]
    @Query(filter: #Predicate<Decision> { $0.deletedAt == nil }, sort: \Decision.decidedAt, order: .reverse)
    private var decisions: [Decision]
    @Query(filter: #Predicate<IssueLog> { $0.deletedAt == nil }, sort: \IssueLog.createdAt, order: .reverse)
    private var issues: [IssueLog]

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        Form {
            Section {
                TextField("Decision", text: Binding(get: { decision.title }, set: { decision.rename(to: $0) }),
                          prompt: Text("What was decided?"), axis: .vertical)
                    .font(.title3.weight(.semibold))
                    .textFieldStyle(.plain)
                HStack(spacing: Spacing.md) {
                    statusMenu(theme)
                    Spacer()
                    Text("Decided \(decision.decidedAt, format: .dateTime.day().month(.abbreviated).year())")
                        .font(.callout)
                        .foregroundStyle(theme.secondaryText)
                }
            }

            Section("Why") {
                markdown(Binding(get: { decision.rationale }, set: { decision.setRationale($0) }), minHeight: 140)
            }
            Section("Alternatives Considered") {
                markdown(Binding(get: { decision.alternatives }, set: { decision.setAlternatives($0) }), minHeight: 100)
            }

            if decision.replacedBy != nil || !decision.liveReplaced.isEmpty {
                Section("History") {
                    if let newer = decision.replacedBy, !newer.isInTrash {
                        linkRow(Text("Replaced by \(newer.title)"), systemImage: "arrow.right.circle") {
                            router.show(.decision(newer.id))
                        }
                    }
                    ForEach(decision.liveReplaced) { older in
                        linkRow(Text("Replaces \(older.title)"), systemImage: "arrow.left.circle") {
                            router.show(.decision(older.id))
                        }
                    }
                }
            }

            Section {
                ForEach(decision.liveResolvedIssues) { issue in
                    HStack {
                        linkRow(Text(issue.title.isEmpty ? String(localized: "Untitled Issue") : issue.title),
                                systemImage: issue.status.systemImage) {
                            router.open(.issue(issue.id))
                        }
                        Button("Unlink", systemImage: "xmark.circle") {
                            step(String(localized: "Unlink Issue")) { issue.link(decision: nil) }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .help("Unlink this issue")
                    }
                }
                Menu("Link an Issue This Resolves", systemImage: "plus.circle") {
                    let candidates = issues.filter { $0.decision == nil }
                    if candidates.isEmpty {
                        Text("Every issue is already linked to a decision")
                    }
                    ForEach(candidates) { issue in
                        Button(issue.title.isEmpty ? String(localized: "Untitled Issue") : issue.title,
                               systemImage: issue.status.systemImage) {
                            step(String(localized: "Link Issue")) { issue.link(decision: decision) }
                        }
                    }
                }
                .fixedSize()
            } header: {
                Text("Resolves Issues")
            }

            Section("Links") {
                Picker("From Plan", selection: Binding(get: { decision.plan }, set: { plan in
                    step(String(localized: "Link Plan")) { decision.link(to: plan) }
                })) {
                    Text("None").tag(BuildPlan?.none)
                    ForEach(plans) { Text($0.title.isEmpty ? String(localized: "Untitled Plan") : $0.title).tag(BuildPlan?.some($0)) }
                }
            }

            Section {
                Button("Move to Trash…", systemImage: "trash", role: .destructive) {
                    trashing = DevTrashRequest(decision)
                }
            }
        }
        .formStyle(.grouped)
        .devTrashConfirmation($trashing)
        .scrollContentBackground(.hidden)
        .navigationTitle(decision.title.isEmpty ? String(localized: "Untitled Decision") : decision.title)
    }

    /// In effect, Replaced by ▸ another decision, or Withdrawn, each explained.
    private func statusMenu(_ theme: WorkspaceTheme) -> some View {
        Menu {
            Button { step(String(localized: "Put Back in Effect")) { decision.reinstate() } } label: {
                Text(DecisionStatus.inEffect.displayName)
                Text(DecisionStatus.inEffect.explanation)
            }
            Menu {
                let others = decisions.filter { $0 !== decision && $0.status == .inEffect }
                if others.isEmpty { Text("No other decision is in effect") }
                ForEach(others) { newer in
                    Button(newer.title.isEmpty ? String(localized: "Untitled Decision") : newer.title) {
                        step(String(localized: "Mark as Replaced")) { decision.replace(with: newer) }
                    }
                }
            } label: {
                Text("Replaced by")
                Text(DecisionStatus.replaced.explanation)
            }
            Button { step(String(localized: "Withdraw Decision")) { decision.withdraw() } } label: {
                Text(DecisionStatus.withdrawn.displayName)
                Text(DecisionStatus.withdrawn.explanation)
            }
        } label: {
            StatusBadge(decision.status.displayName, systemImage: decision.status.systemImage,
                        tint: decision.status.tint(theme))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Change whether this decision is still followed")
    }

    private func linkRow(_ title: Text, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label { title.lineLimit(1) } icon: { Image(systemName: systemImage) }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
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
