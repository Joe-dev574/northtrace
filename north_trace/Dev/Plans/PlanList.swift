//
//  PlanList.swift
//  north_trace
//
//  Ported from Helix 1's Views/Dev/BuildPlansView.swift (Phase 8, file 92; its row is
//  PlanRow.swift and its New Plan sheet NewPlanSheet.swift): the build plans, grouped by stage.
//  Which plans it shows and in what order is Core's `PlanListing` (tested). Changes from Helix:
//  - Selection is the router's; Helix bound a `ContentItem` and set it from a tap gesture.
//  - The toolbar is fixed: New Plan (⇧⌘P, the AGENTS Dev shortcut) and a Filter menu with the
//    project to show. One stage only (set from Dev Home, file 97) shows as a chip above the
//    list, never a toolbar item, as in Helix. It can also be shown inside a project's page,
//    reading the page's search, like the issue list.
//  - Move to Trash, undoable, takes the plan's tasks with it (decision 9CE7EC8C), instead of
//    Delete Plan… with a confirmation (Dev deletion is file 96).
//  - The right-click Next step changes the stage right there, or opens the plan when it
//    needs the plan's page, as in Helix.
//  - Section headings have plural forms ("Building, 3 plans"); Helix showed "Building (3)".
//  The Dev help button returned with the in-app help (file 110): `HelpButton` opens the Dev page.
//

import Core
import Design
import SwiftData
import SwiftUI

struct PlanList: View {
    /// The project whose plans are listed, or `nil` for the filter menu's choice.
    var project: Project?
    /// The project page's shared search, when the list is shown inside it.
    var controls: ProjectListControls?

    /// The one stage shown, when Dev Home asked for it (`""` for all).
    static let stageFilterKey = "plans.stageFilter"

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @AppStorage(PlanList.stageFilterKey) private var stageFilterRaw = ""
    @State private var projectScope = PlanListing.ProjectScope.all
    @State private var query = ""
    @State private var showsNewPlan = false
    @State private var trashing: DevTrashRequest?

    @Query(filter: #Predicate<BuildPlan> { $0.deletedAt == nil }) private var plans: [BuildPlan]
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil && !$0.isArchived }, sort: \Project.title)
    private var projects: [Project]

    private var activeQuery: String { controls?.query ?? query }
    private var stage: BuildStatus? { BuildStatus(rawValue: stageFilterRaw) }
    private var scope: PlanListing.ProjectScope { project.map { .project($0.id) } ?? projectScope }

    /// The project new plans go in: this list's, or the one picked in the filter.
    private var targetProject: Project? {
        if let project { return project }
        guard case .project(let id) = projectScope else { return nil }
        return projects.first { $0.id == id }
    }

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        let groups = PlanListing.groups(plans, filter: .init(project: scope, stage: stage, query: activeQuery))
        List(selection: Binding(get: { router.detail }, set: { router.show($0) })) {
            ForEach(groups) { group in
                Section {
                    ForEach(group.plans) { plan in
                        PlanRow(plan: plan)
                            .tag(NavigationTarget.plan(plan.id))
                            .themedSelection(NavigationTarget.plan(plan.id), router: router)
                            .contextMenu { menu(for: plan) }
                    }
                } header: {
                    HStack {
                        Text(group.status.displayName)
                        Spacer()
                        Text("\(group.plans.count) plans").monospacedDigit()
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .devTrashConfirmation($trashing)
        .overlay { emptyState(isEmpty: groups.isEmpty) }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let stage { stageChip(stage, theme) }
        }
        .modifier(StandaloneListChrome(isEmbedded: controls != nil, query: $query, prompt: Text("Filter Plans")) {
            toolbar
        })
        .navigationTitle(project.map { String(localized: "\($0.title) Plans") } ?? String(localized: "Build Plans"))
        .sheet(isPresented: $showsNewPlan) {
            NewPlanSheet(project: targetProject) { plan in router.show(.plan(plan.id)) }
        }
    }

    @ViewBuilder
    private func menu(for plan: BuildPlan) -> some View {
        if let next = plan.nextAction {
            Button("Next: \(next.label.title)", systemImage: "arrow.right.circle") {
                // Stage changes happen here; anything that needs the plan's page opens it.
                if !plan.performStageChange(next, undoManager: context.undoManager) {
                    router.show(.plan(plan.id))
                }
            }
            Divider()
        }
        Button("Move to Trash…", systemImage: "trash", role: .destructive) {
            trashing = DevTrashRequest(plan)
        }
    }

    private func stageChip(_ stage: BuildStatus, _ theme: WorkspaceTheme) -> some View {
        HStack(spacing: Spacing.sm) {
            Label("Showing \(stage.displayName) plans", systemImage: stage.systemImage)
                .font(.callout.weight(.medium))
                .foregroundStyle(stage.tint(theme))
            Spacer()
            Button("Show All", systemImage: "xmark.circle.fill") { stageFilterRaw = "" }
                .buttonStyle(.borderless)
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.xs + 2)
        .background(stage.tint(theme).opacity(0.1))
    }

    @ViewBuilder
    private func emptyState(isEmpty: Bool) -> some View {
        if isEmpty {
            if !activeQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                ContentUnavailableView.search(text: activeQuery)
            } else if !plans.isEmpty && (stage != nil || scope != .all) {
                ContentUnavailableView {
                    Label("No Matching Plans", systemImage: "line.3.horizontal.decrease.circle")
                } description: {
                    Text("No plans match this filter. Choose Show All, or All Projects in the filter menu.")
                }
            } else {
                ContentUnavailableView {
                    Label("No Build Plans", systemImage: "doc.text.below.ecg")
                } description: {
                    Text("Start a plan when a feature or version needs a shape: what you're building, why, and what done means. Templates get you past the blank page (⇧⌘P).")
                } actions: {
                    Button("New Plan…") { showsNewPlan = true }
                }
            }
        }
    }

    /// The same items whatever the list holds: toolbars are fixed per screen.
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button("New Plan", systemImage: "plus") { showsNewPlan = true }
                .keyboardShortcut("p", modifiers: [.command, .shift])
                .help("New Build Plan (⇧⌘P)")
        }
        ToolbarItem {
            Menu {
                Picker("Project", selection: $projectScope) {
                    Text("All Projects").tag(PlanListing.ProjectScope.all)
                    Text("No Project").tag(PlanListing.ProjectScope.none)
                    if !projects.isEmpty { Divider() }
                    ForEach(projects) { project in
                        Text(project.title).tag(PlanListing.ProjectScope.project(project.id))
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Label("Filter", systemImage: projectScope == .all
                      ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
            }
            .help("Show one project's plans")
        }
        ToolbarItem { HelpButton(topic: "dev") }
    }
}
