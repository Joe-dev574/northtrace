//
//  LibrarySections.swift
//  north_trace
//
//  Split from Helix 1's SidebarView.swift (Phase 4, file 53): the fixed rows at the top
//  (Library and Tasks) and the Trash row at the bottom, with their counts. Changes from Helix:
//  - Counts come from `TaskBadges` (Core, tested), which uses the tasks' own Upcoming and
//    Overdue rules, so the badge matches the list.
//  - Capture counts captures waiting to be sorted (`Capture.waiting`), not tasks with a flag.
//  - The Trash count is the Trash screen's own rows (Core's `TrashRows`): every kind it
//    lists, with what went with a folder or project counted once, inside it. Helix counted
//    notes and tasks only (and NorthTrace's first count left out Dev items, journal #504).
//  - Dropped rows: Calendar (after the first release, decision 138EBDF5), Apple Sync (part of
//    Settings, Phase 10) and Helix Docs (a Help menu command, Phase 10).
//

import Core
import SwiftData
import SwiftUI

struct LibrarySections: View {
    @Query(filter: #Predicate<UserTask> { $0.deletedAt == nil && !$0.isCompleted })
    private var openTasks: [UserTask]
    @Query(filter: #Predicate<Note> { $0.deletedAt == nil })
    private var notes: [Note]
    @Query(filter: #Predicate<Capture> { $0.deletedAt == nil })
    private var captures: [Capture]

    var body: some View {
        let tasks = TaskBadges(tasks: openTasks.filter(\.isLive))
        Section("Library") {
            SidebarRow(.today, badge: tasks.today)
            SidebarRow(.capture, badge: Capture.waiting(captures.filter(\.isLive)).count)
            SidebarRow(.notes, badge: notes.count)
            SidebarRow(.search)
            SidebarRow(.calendar)
        }
        Section("Tasks") {
            ForEach([SidebarSection.allTasks, .upcoming, .overdue, .flagged], id: \.self) { section in
                SidebarRow(section, badge: tasks[section] ?? 0)
            }
        }
    }
}

struct TrashSection: View {
    @Query(filter: #Predicate<Note> { $0.deletedAt != nil }) private var notes: [Note]
    @Query(filter: #Predicate<UserTask> { $0.deletedAt != nil }) private var tasks: [UserTask]
    @Query(filter: #Predicate<Capture> { $0.deletedAt != nil }) private var captures: [Capture]
    @Query(filter: #Predicate<Project> { $0.deletedAt != nil }) private var projects: [Project]
    @Query(filter: #Predicate<Folder> { $0.deletedAt != nil }) private var folders: [Folder]
    @Query(filter: #Predicate<BuildPlan> { $0.deletedAt != nil }) private var plans: [BuildPlan]
    @Query(filter: #Predicate<IssueLog> { $0.deletedAt != nil }) private var issues: [IssueLog]
    @Query(filter: #Predicate<Decision> { $0.deletedAt != nil }) private var decisions: [Decision]
    @Query(filter: #Predicate<Release> { $0.deletedAt != nil }) private var releases: [Release]
    @Query(filter: #Predicate<Constitution> { $0.deletedAt != nil }) private var constitutions: [Constitution]

    var body: some View {
        Section {
            SidebarRow(.trash, badge: TrashRows.count(
                projects: projects, folders: folders, notes: notes, tasks: tasks, captures: captures,
                plans: plans, issues: issues, decisions: decisions, releases: releases,
                constitutions: constitutions))
        }
    }
}
