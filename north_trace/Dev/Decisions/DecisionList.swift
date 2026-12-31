//
//  DecisionList.swift
//  north_trace
//
//  Ported from Helix 1's Views/Dev/DecisionLogView.swift (Phase 8, file 89; its New Decision
//  sheet is NewDecisionSheet.swift): the decision log, grouped In effect and (when shown)
//  Replaced and Withdrawn. Which decisions it shows and in what order is Core's
//  `DecisionListing` (tested). Changes from Helix:
//  - Selection is the router's; Helix bound a `ContentItem` and set it from a tap gesture.
//  - The toolbar is fixed: New Decision (⇧⌘D, the AGENTS Dev shortcut) and a Filter menu with
//    Show Replaced and Withdrawn, remembered. Helix's toggle reset at every launch.
//  - Move to Trash, undoable, from the right-click menu, instead of delete-for-good with a
//    snapshot undo (Dev deletion is file 96).
//  - Section headings have plural forms; colours are the theme's and Design's; the search
//    matches every word, ignoring accents.
//  The Dev help button returned with the in-app help (file 110): `HelpButton` opens the Dev page.
//

import Core
import Design
import SwiftData
import SwiftUI

struct DecisionList: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @AppStorage("decisions.showsRetired") private var showsRetired = false
    @State private var query = ""
    @State private var showsNewDecision = false
    @State private var trashing: DevTrashRequest?

    @Query(filter: #Predicate<Decision> { $0.deletedAt == nil }) private var decisions: [Decision]

    var body: some View {
        let groups = DecisionListing.groups(decisions, showsRetired: showsRetired, query: query)
        List(selection: Binding(get: { router.detail }, set: { router.show($0) })) {
            section(.inEffect, groups.inEffect)
            if showsRetired {
                section(.replaced, groups.replaced)
                section(.withdrawn, groups.withdrawn)
            }
        }
        .scrollContentBackground(.hidden)
        .devTrashConfirmation($trashing)
        .overlay {
            if groups.isEmpty {
                if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                    ContentUnavailableView.search(text: query)
                } else {
                    ContentUnavailableView {
                        Label("No Decisions", systemImage: "bookmark.circle")
                    } description: {
                        Text("Record a decision you'd forget in three months: the approach you chose, what you turned down, the trade-off (⇧⌘D).")
                    } actions: {
                        Button("New Decision…") { showsNewDecision = true }
                    }
                }
            }
        }
        .searchable(text: $query, placement: .toolbar, prompt: Text("Filter Decisions"))
        .navigationTitle(String(localized: "Decisions"))
        .toolbar { toolbar }
        .sheet(isPresented: $showsNewDecision) {
            NewDecisionSheet { decision in router.show(.decision(decision.id)) }
        }
    }

    @ViewBuilder
    private func section(_ status: DecisionStatus, _ decisions: [Decision]) -> some View {
        if !decisions.isEmpty {
            Section {
                ForEach(decisions) { decision in
                    DecisionRow(decision: decision)
                        .tag(NavigationTarget.decision(decision.id))
                        .themedSelection(NavigationTarget.decision(decision.id), router: router)
                        .contextMenu {
                            Button("Move to Trash…", systemImage: "trash", role: .destructive) {
                                trashing = DevTrashRequest(decision)
                            }
                        }
                }
            } header: {
                HStack {
                    Text(status.displayName)
                    Spacer()
                    Text("\(decisions.count) decisions").monospacedDigit()
                }
            }
        }
    }

    /// The same items whatever the list holds: toolbars are fixed per screen.
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button("New Decision", systemImage: "plus") { showsNewDecision = true }
                .keyboardShortcut("d", modifiers: [.command, .shift])
                .help("New Decision (⇧⌘D)")
        }
        ToolbarItem {
            Menu {
                Toggle("Show Replaced and Withdrawn", systemImage: "archivebox", isOn: $showsRetired)
            } label: {
                Label("Filter", systemImage: showsRetired
                      ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
            }
            .help("Show decisions that were replaced or withdrawn")
        }
        ToolbarItem { HelpButton(topic: "dev") }
    }
}

extension DecisionStatus {
    func tint(_ theme: WorkspaceTheme) -> Color {
        switch self {
        case .inEffect: theme.tint
        case .replaced: .attention
        case .withdrawn: theme.secondaryTextColor
        }
    }
}

/// One decision: its status, title (struck through once retired), date and plan.
private struct DecisionRow: View {
    let decision: Decision

    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        if decision.isLive {
            HStack(spacing: Spacing.sm) {
                Image(systemName: decision.status.systemImage)
                    .foregroundStyle(decision.status.tint(theme))
                VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                    Text(decision.title.isEmpty ? String(localized: "Untitled Decision") : decision.title)
                        .lineLimit(2)
                        .strikethrough(decision.isRetired, color: theme.secondaryTextColor)
                    HStack(spacing: Spacing.sm) {
                        Text(decision.decidedAt, format: .dateTime.day().month(.abbreviated).year())
                        if let plan = decision.plan, !plan.isInTrash {
                            Label(plan.title, systemImage: "doc.text").lineLimit(1)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
                }
            }
            .padding(.vertical, Spacing.xs / 2)
            .accessibilityElement(children: .combine)
        }
    }
}
