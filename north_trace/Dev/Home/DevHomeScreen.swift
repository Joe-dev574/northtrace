//
//  DevHomeScreen.swift
//  north_trace
//
//  Ported from Helix 1's Views/Dev/DevHomeView.swift (Phase 8, file 97; 744 lines), split into
//  this screen (the search and the welcome), DevHomeDashboard (the cards) and
//  DevHomeComponents (card, row and wording). Changes from Helix:
//  - The search covers plans, issues, decisions and releases (with their App Review notes),
//    every word, through Core's `DevHome.search`; results open their item in its own section.
//    Section headings have plural forms ("Plans, 3"), not "Plans (3)".
//  - With nothing in the Dev module yet, the welcome says what each part is for and that the
//    Dev module is optional (AGENTS: "The Dev module is always presented as optional").
//  - No toolbar items: Helix's only one was the help button, which comes back with the in-app help (file 110).
//

import Core
import Design
import SwiftData
import SwiftUI

struct DevHomeScreen: View {
    @Environment(AppRouter.self) private var router
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @State private var query = ""

    @Query(filter: #Predicate<BuildPlan> { $0.deletedAt == nil }) private var plans: [BuildPlan]
    @Query(filter: #Predicate<IssueLog> { $0.deletedAt == nil }) private var issues: [IssueLog]
    @Query(filter: #Predicate<Decision> { $0.deletedAt == nil }) private var decisions: [Decision]
    @Query(filter: #Predicate<Release> { $0.deletedAt == nil }) private var releases: [Release]
    @Query(filter: #Predicate<DevTask> { $0.deletedAt == nil && $0.isTechDebt }) private var debtTasks: [DevTask]

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        Group {
            if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                results(DevHome.search(query, plans: plans, issues: issues, decisions: decisions, releases: releases), theme)
            } else if DevHome.isEmpty(plans: plans, issues: issues, decisions: decisions, releases: releases) {
                welcome
            } else {
                DevHomeDashboard(plans: plans, issues: issues, decisions: decisions, releases: releases,
                                 tasks: debtTasks, theme: theme)
            }
        }
        .searchable(text: $query, placement: .toolbar, prompt: Text("Search Plans, Issues, Decisions, Releases"))
        .navigationTitle(SidebarSection.devHome.displayName ?? "")
    }

    private var welcome: some View {
        ContentUnavailableView {
            Label("Your Dev Home", systemImage: "square.grid.2x2")
        } description: {
            Text("The Dev module is optional, for people who build software. Start a build plan for the next feature (⇧⌘P); when a version is ready for the App Store, start a release (⇧⌘R). Dev Home then shows the whole path from idea to release.")
        } actions: {
            Button("Go to Build Plans") { router.select(.plans) }
            Button("Go to Releases") { router.select(.releases) }
        }
    }

    @ViewBuilder
    private func results(_ hits: DevHome.SearchResults, _ theme: WorkspaceTheme) -> some View {
        if hits.isEmpty {
            ContentUnavailableView.search(text: query)
        } else {
            List {
                if !hits.plans.isEmpty {
                    Section {
                        ForEach(hits.plans) { plan in
                            DevHomeRow(title: plan.title, subtitle: plan.status.displayName,
                                       systemImage: "doc.text.below.ecg", theme: theme) { router.open(.plan(plan.id)) }
                        }
                    } header: { header(Text("Build Plans"), hits.plans.count) }
                }
                if !hits.issues.isEmpty {
                    Section {
                        ForEach(hits.issues) { issue in
                            DevHomeRow(title: issue.title, subtitle: issue.status.displayName,
                                       systemImage: issue.isTechDebt ? "exclamationmark.triangle" : "ant.circle",
                                       theme: theme) { router.open(.issue(issue.id)) }
                        }
                    } header: { header(Text("Issues"), hits.issues.count) }
                }
                if !hits.decisions.isEmpty {
                    Section {
                        ForEach(hits.decisions) { decision in
                            DevHomeRow(title: decision.title, subtitle: decision.status.displayName,
                                       systemImage: "bookmark.circle", theme: theme) { router.open(.decision(decision.id)) }
                        }
                    } header: { header(Text("Decisions"), hits.decisions.count) }
                }
                if !hits.releases.isEmpty {
                    Section {
                        ForEach(hits.releases) { release in
                            DevHomeRow(title: DevHomeWording.releaseName(release), subtitle: release.status.displayName,
                                       systemImage: "shippingbox", theme: theme) { router.open(.release(release.id)) }
                        }
                    } header: { header(Text("Releases"), hits.releases.count) }
                }
            }
            .scrollContentBackground(.hidden)
        }
    }

    private func header(_ title: Text, _ count: Int) -> some View {
        HStack {
            title
            Spacer()
            Text("\(count) found").monospacedDigit()
        }
    }
}
