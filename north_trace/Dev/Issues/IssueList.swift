//
//  IssueList.swift
//  north_trace
//
//  Ported from Helix 1's Views/Dev/IssueLogView.swift (Phase 8, file 88): the issue list,
//  grouped Open, Investigating and (when shown) Resolved. Which issues it shows and in what
//  order is Core's `IssueListing` (tested); rows are IssueRow.swift. Changes from Helix:
//  - Selection is the router's; Helix bound a `ContentItem` and set it from a tap gesture.
//  - The toolbar is fixed: New Issue (⇧⌘I, the AGENTS Dev shortcut) and a Filter menu
//    (Show Resolved, Tech Debt Only). Inside a project's page (Phase 8, with the project page's
//    Issues segment) it reads the page's search and adds no toolbar of its own.
//  - Delete is Move to Trash, undoable, from the right-click menu; Helix deleted for good after
//    a confirmation and rebuilt the issue from a snapshot to undo (Dev deletion is file 96).
//  - Resolve and Reopen are in the right-click menu (Helix had a leading swipe only).
//  - Section headings have plural forms ("Open, 5 issues"); Helix showed "Open (5)".
//  The Dev help button returned with the in-app help (file 110): `HelpButton` opens the Dev page.
//  Dropped: the stable `.id` on the sheet.
//

import Core
import Design
import SwiftData
import SwiftUI

struct IssueList: View {
    /// The project whose issues are listed (directly or through its plans), or `nil` for all.
    var project: Project?
    /// The project page's shared search, when the list is shown inside it.
    var controls: ProjectListControls?

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @AppStorage("issues.showsResolved") private var showsResolved = false
    @AppStorage("issues.techDebtOnly") private var techDebtOnly = false
    @State private var query = ""
    @State private var showsNewIssue = false
    @State private var trashing: DevTrashRequest?

    @Query(filter: #Predicate<IssueLog> { $0.deletedAt == nil }) private var issues: [IssueLog]

    private var activeQuery: String { controls?.query ?? query }

    var body: some View {
        let groups = IssueListing.groups(issues, filter: .init(projectID: project?.id, showsResolved: showsResolved,
                                                               techDebtOnly: techDebtOnly, query: activeQuery))
        List(selection: Binding(get: { router.detail }, set: { router.show($0) })) {
            section(Text("Open"), groups.open)
            section(Text("Investigating"), groups.investigating)
            if showsResolved { section(Text("Resolved"), groups.resolved) }
        }
        .scrollContentBackground(.hidden)
        .overlay { emptyState(isEmpty: groups.isEmpty) }
        .devTrashConfirmation($trashing)
        .modifier(StandaloneListChrome(isEmbedded: controls != nil, query: $query, prompt: Text("Filter Issues")) {
            toolbar
        })
        .navigationTitle(project.map { String(localized: "\($0.title) Issues") } ?? String(localized: "Issues"))
        .sheet(isPresented: $showsNewIssue) {
            NewIssueSheet(project: project) { issue in router.show(.issue(issue.id)) }
        }
    }

    @ViewBuilder
    private func section(_ title: Text, _ issues: [IssueLog]) -> some View {
        if !issues.isEmpty {
            Section {
                ForEach(issues) { issue in
                    IssueRow(issue: issue)
                        .tag(NavigationTarget.issue(issue.id))
                        .themedSelection(NavigationTarget.issue(issue.id), router: router)
                        .contextMenu { menu(for: issue) }
                }
            } header: {
                HStack {
                    title
                    Spacer()
                    Text("\(issues.count) issues").monospacedDigit()
                }
            }
        }
    }

    @ViewBuilder
    private func menu(for issue: IssueLog) -> some View {
        if issue.status == .resolved {
            Button("Reopen", systemImage: "arrow.uturn.backward.circle") {
                step(String(localized: "Reopen Issue")) { issue.setStatus(.open) }
            }
        } else {
            Button("Resolve", systemImage: "checkmark.circle") {
                step(String(localized: "Resolve Issue")) { issue.resolve() }
            }
        }
        Divider()
        Button("Move to Trash…", systemImage: "trash", role: .destructive) {
            trashing = DevTrashRequest(issue)
        }
    }

    @ViewBuilder
    private func emptyState(isEmpty: Bool) -> some View {
        if isEmpty {
            if !activeQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                ContentUnavailableView.search(text: activeQuery)
            } else {
                ContentUnavailableView {
                    Label(showsResolved ? "No Issues" : "No Open Issues", systemImage: "ant.circle")
                } description: {
                    Text(showsResolved
                         ? "Log an issue you'll come back to: what broke, what you tried, half-known causes (⇧⌘I)."
                         : "Every issue here is resolved. Turn on Show Resolved in the filter menu to see them.")
                } actions: {
                    Button("New Issue…") { showsNewIssue = true }
                }
            }
        }
    }

    /// The same items whatever the list holds: toolbars are fixed per screen.
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button("New Issue", systemImage: "plus") { showsNewIssue = true }
                .keyboardShortcut("i", modifiers: [.command, .shift])
                .help("New Issue (⇧⌘I)")
        }
        ToolbarItem {
            Menu {
                Toggle("Show Resolved", systemImage: "checkmark.circle", isOn: $showsResolved)
                Toggle("Tech Debt Only", systemImage: "exclamationmark.triangle", isOn: $techDebtOnly)
            } label: {
                Label("Filter", systemImage: showsResolved || techDebtOnly
                      ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
            }
            .help("Show resolved issues, or only tech debt")
        }
        ToolbarItem { HelpButton(topic: "dev") }
    }

    private func step(_ name: String, _ change: () -> Void) {
        UndoStep.perform(name, undoManager: context.undoManager, change)
    }
}
