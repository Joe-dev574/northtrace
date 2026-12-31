//
//  TechDebtList.swift
//  north_trace
//
//  Ported from Helix 1's Views/Dev/TechDebtView.swift (Phase 8, file 93): everything flagged as
//  tech debt, issues and plan tasks together, oldest first. Which items it shows is Core's
//  `TechDebt.items` (tested since Phase 2). Changes from Helix:
//  - Selection is the router's: an issue opens its page, a plan task opens its plan. Helix set
//    a `ContentItem` from a tap gesture and painted its own highlight.
//  - Delete was a hard delete with no undo. Now the menu has Move to Trash (undoable), and also
//    Resolve / Complete and Not Tech Debt, so paying debt off doesn't mean deleting it.
//  - The toolbar is fixed: a Filter menu with Show Resolved and Done, remembered. Helix's
//    "Hide resolved" toggle reset at every launch.
//  - The age is worded with plural forms from Core's `daysOpen` ("12 days old", "Closed after
//    3 days"); Helix's English `ageDescription` measured a resolved issue up to today through
//    the protocol (fixed in Core, file 29).
//  - Colours are the theme's and Design's (Helix used fixed red and blue); a task row shows its
//    plan, an issue row its severity.
//  The Dev help button returned with the in-app help (file 110): `HelpButton` opens the Dev page.
//  Dropped: the swipe action (the right-click menu has it).
//

import Core
import Design
import SwiftData
import SwiftUI

struct TechDebtList: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @AppStorage("techDebt.showsClosed") private var showsClosed = false
    @State private var query = ""
    @State private var trashing: DevTrashRequest?

    @Query(filter: #Predicate<IssueLog> { $0.deletedAt == nil && $0.isTechDebt }) private var issues: [IssueLog]
    @Query(filter: #Predicate<DevTask> { $0.deletedAt == nil && $0.isTechDebt }) private var tasks: [DevTask]

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        let items = TechDebt.items(issues: issues, tasks: tasks, includeClosed: showsClosed, query: query)
        List(selection: Binding(get: { router.detail }, set: { router.show($0) })) {
            ForEach(items, id: \.id) { item in
                DebtRow(item: item, theme: theme)
                    .tag(target(of: item))
                    .themedSelection(isSelected: target(of: item).map { router.detail == $0 } ?? false)
                    .contextMenu { menu(for: item) }
            }
        }
        .scrollContentBackground(.hidden)
        .devTrashConfirmation($trashing)
        .overlay { emptyState(isEmpty: items.isEmpty) }
        .searchable(text: $query, placement: .toolbar, prompt: Text("Filter Tech Debt"))
        .navigationTitle(String(localized: "Tech Debt"))
        .toolbar {
            ToolbarItem {
                Menu {
                    Toggle("Show Resolved and Done", systemImage: "checkmark.circle", isOn: $showsClosed)
                } label: {
                    Label("Filter", systemImage: showsClosed
                          ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                }
                .help("Show tech debt that's been paid off")
            }
            ToolbarItem { HelpButton(topic: "dev") }
        }
    }

    /// Where a row leads: an issue's page, or a plan task's plan.
    private func target(of item: any DebtSurfaceable) -> NavigationTarget? {
        switch item {
        case let issue as IssueLog: .issue(issue.id)
        case let task as DevTask: task.buildPlan.map { .plan($0.id) }
        default: nil
        }
    }

    @ViewBuilder
    private func menu(for item: any DebtSurfaceable) -> some View {
        if let issue = item as? IssueLog {
            if issue.status == .resolved {
                Button("Reopen", systemImage: "arrow.uturn.backward.circle") {
                    step(String(localized: "Reopen Issue")) { issue.setStatus(.open) }
                }
            } else {
                Button("Resolve", systemImage: "checkmark.circle") {
                    step(String(localized: "Resolve Issue")) { issue.resolve() }
                }
            }
            Button("Not Tech Debt", systemImage: "exclamationmark.triangle") {
                step(String(localized: "Not Tech Debt")) { issue.setTechDebt(false) }
            }
        } else if let task = item as? DevTask {
            Button(task.isCompleted ? "Mark as Not Done" : "Mark as Done", systemImage: "checkmark.circle") {
                step(task.isCompleted ? String(localized: "Reopen Task") : String(localized: "Complete Task")) {
                    task.toggleCompletion()
                }
            }
            Button("Not Tech Debt", systemImage: "exclamationmark.triangle") {
                step(String(localized: "Not Tech Debt")) { task.setTechDebt(false) }
            }
        }
        Divider()
        if let issue = item as? IssueLog {
            Button("Move to Trash…", systemImage: "trash", role: .destructive) {
                trashing = DevTrashRequest(issue)
            }
        } else if let task = item as? DevTask {
            // A plan's task is one of its parts: it goes straight to the Trash, undoably.
            Button("Move to Trash", systemImage: "trash", role: .destructive) {
                step(String(localized: "Move to Trash")) { task.moveToTrash() }
            }
        }
    }

    @ViewBuilder
    private func emptyState(isEmpty: Bool) -> some View {
        if isEmpty {
            if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                ContentUnavailableView {
                    Label("No Tech Debt", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Shortcuts you'll pay for later show up here. Flag an issue as Tech Debt on its page, or a plan's task from its right-click menu.")
                }
            }
        }
    }

    private func step(_ name: String, _ change: () -> Void) {
        UndoStep.perform(name, undoManager: context.undoManager, change)
    }
}

/// One tech-debt item: its kind, title, where it lives and how old it is.
private struct DebtRow: View {
    let item: any DebtSurfaceable
    let theme: WorkspaceTheme

    var body: some View {
        let days = item.daysOpen()
        HStack(spacing: Spacing.sm) {
            Image(systemName: item.debtKind.systemImage)
                .foregroundStyle(item.isDebtOpen ? Color.attention : theme.secondaryTextColor)
                .accessibilityLabel(item.debtKind.displayName)
            VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                Text(item.title.isEmpty ? String(localized: "Untitled") : item.title)
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .strikethrough(!item.isDebtOpen, color: theme.secondaryTextColor)
                HStack(spacing: Spacing.sm) {
                    Text(item.debtKind.displayName)
                    if let issue = item as? IssueLog {
                        Text(issue.severity.displayName).foregroundStyle(issue.severity.tint(theme))
                    }
                    if let plan = (item as? DevTask)?.buildPlan, !plan.isInTrash {
                        Label(plan.title, systemImage: "doc.text").lineLimit(1)
                    }
                    if !item.isDebtOpen {
                        Text("Closed after \(days) days")
                    } else if days == 0 {
                        Text("New today")
                    } else {
                        Text("\(days) days old")
                    }
                }
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, Spacing.xs / 2)
        .accessibilityElement(children: .combine)
    }
}
