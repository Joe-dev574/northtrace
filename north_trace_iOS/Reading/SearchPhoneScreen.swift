//
//  SearchPhoneScreen.swift
//  north_trace_iOS
//
//  Search on iPhone and iPad (Phase 10c, new in NorthTrace; the Mac's SearchList is file 86):
//  one search of everything (notes, tasks, projects, build plans, issues, decisions, releases,
//  Constitutions and the help), and with nothing typed, places to browse (Dev at a Glance
//  among them). Which items match and their order are Core's (`SearchRanking`,
//  `HelpLibrary.matching`), so the phone finds what the Mac finds. A task opens where it can be
//  ticked and rescheduled; notes and Dev pages stay read-only.
//

import Core
import Design
import SwiftData
import SwiftUI

struct SearchPhoneScreen: View {
    @State private var query = ""
    /// The query the results are for: `query` once typing pauses.
    @State private var searched = ""

    @Query(filter: #Predicate<Note> { $0.deletedAt == nil }) private var notes: [Note]
    @Query(filter: #Predicate<UserTask> { $0.deletedAt == nil }) private var tasks: [UserTask]
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil }) private var projects: [Project]
    @Query(filter: #Predicate<BuildPlan> { $0.deletedAt == nil }) private var plans: [BuildPlan]
    @Query(filter: #Predicate<IssueLog> { $0.deletedAt == nil }) private var issues: [IssueLog]
    @Query(filter: #Predicate<Decision> { $0.deletedAt == nil }) private var decisions: [Decision]
    @Query(filter: #Predicate<Release> { $0.deletedAt == nil }) private var releases: [Release]
    @Query(filter: #Predicate<Constitution> { $0.deletedAt == nil }) private var constitutions: [Constitution]

    var body: some View {
        ReadingSplitView(takesHandoff: true) { selection in
            Group {
                if searched.trimmingCharacters(in: .whitespaces).isEmpty {
                    BrowseList(selection: selection)
                } else {
                    results(selection: selection)
                }
            }
            .navigationTitle("Search")
            .searchable(text: $query, prompt: Text("Search Everything"))
            // Restarted by each keystroke, so the search runs once typing pauses.
            .task(id: query) {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                searched = query
            }
        }
    }

    private func results(selection: Binding<ReadTarget?>) -> some View {
        let now = Date.now
        let found = (
            notes: SearchRanking.notes(notes, query: searched),
            tasks: SearchRanking.tasks(tasks, query: searched),
            projects: SearchRanking.projects(projects, query: searched),
            plans: SearchRanking.plans(plans, query: searched),
            issues: SearchRanking.issues(issues, query: searched),
            decisions: SearchRanking.decisions(decisions, query: searched),
            releases: SearchRanking.releases(releases, query: searched),
            constitutions: SearchRanking.constitutions(constitutions, query: searched),
            help: HelpLibrary.bundled.matching(searched))
        let isEmpty = found.notes.isEmpty && found.tasks.isEmpty && found.projects.isEmpty
            && found.plans.isEmpty && found.issues.isEmpty && found.decisions.isEmpty
            && found.releases.isEmpty && found.constitutions.isEmpty && found.help.isEmpty
        return List(selection: selection) {
            section(found.notes, header: { Text("\($0) notes") }) { NoteLink(note: $0) }
            section(found.tasks, header: { Text("\($0) tasks") }) { TaskLink(task: $0, now: now) }
            section(found.projects, header: { Text("\($0) projects") }) { ProjectLink(project: $0) }
            section(found.plans, header: { Text("\($0) build plans") }) { PlanLink(plan: $0) }
            section(found.issues, header: { Text("\($0) issues") }) { IssueLink(issue: $0) }
            section(found.decisions, header: { Text("\($0) decisions") }) { DecisionLink(decision: $0) }
            section(found.releases, header: { Text("\($0) releases") }) { ReleaseLink(release: $0) }
            section(found.constitutions, header: { Text("\($0) Constitutions") }) {
                ConstitutionLink(constitution: $0)
            }
            section(found.help, header: { Text("\($0) help pages") }) { HelpLink(topic: $0) }
        }
        .overlay {
            if isEmpty {
                ContentUnavailableView.search(text: searched)
            }
        }
    }

    /// A section of results with its count, left out when nothing of that kind matched.
    @ViewBuilder
    private func section<Item: Identifiable, Row: View>(
        _ items: [Item], header: (Int) -> Text, @ViewBuilder row: @escaping (Item) -> Row
    ) -> some View {
        if !items.isEmpty {
            Section {
                ForEach(items, content: row)
            } header: {
                header(items.count)
            }
        }
    }
}

/// What the Search tab shows before anything is typed: places to browse.
private struct BrowseList: View {
    @Binding var selection: ReadTarget?

    @Query(filter: #Predicate<Project> { $0.deletedAt == nil && !$0.isArchived }, sort: \Project.sortOrder)
    private var projects: [Project]
    @Query(filter: #Predicate<BuildPlan> { $0.deletedAt == nil }, sort: \BuildPlan.updatedAt, order: .reverse)
    private var plans: [BuildPlan]
    @Query(filter: #Predicate<Constitution> { $0.deletedAt == nil }, sort: \Constitution.name)
    private var constitutions: [Constitution]

    var body: some View {
        List(selection: $selection) {
            Section {
                Text("Search every note, task, project and Dev item, and the help. Words can be in any order.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if !projects.isEmpty {
                Section("Projects") {
                    ForEach(projects) { ProjectLink(project: $0) }
                }
            }
            Section("Dev") {
                NavigationLink(value: ReadTarget.devGlance) {
                    Label("Dev at a Glance", systemImage: "hammer")
                }
                ForEach(plans) { PlanLink(plan: $0) }
            }
            if !constitutions.isEmpty {
                Section("Constitutions") {
                    ForEach(constitutions) { ConstitutionLink(constitution: $0) }
                }
            }
            Section("Help") {
                NavigationLink(value: ReadTarget.helpContents) {
                    Label("NorthTrace Help", systemImage: "questionmark.circle")
                }
            }
        }
    }
}
