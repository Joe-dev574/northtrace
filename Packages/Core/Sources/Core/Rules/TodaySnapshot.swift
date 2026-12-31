//
//  TodaySnapshot.swift
//  Core
//
//  Ported from Helix 1's DashboardSnapshot.swift (Phase 7, file 84): the numbers the Today
//  screen (file 85) shows, worked out from the items its queries read, so they're tested
//  without a screen. Changes from Helix:
//  - The task and Dev counts are the sidebar's own (`TaskBadges`, `DevBadges`), so Today and
//    the sidebar can never disagree. Helix counted again here, with its own Upcoming rule
//    (one of three it had; decision 8DD62E19 made it one: the next 7 days).
//  - Projects are sorted by their place in the sidebar, then title, then id, the same on every
//    device. Helix's comparison ("sortOrder is lower OR created later") wasn't a consistent
//    order, so two projects could each sort before the other and the list could jump.
//  - Captures waiting are the Capture model's (`Capture.waiting`); Helix counted tasks marked
//    as its Capture bucket (`isJunkDrawer`).
//  - The date is passed in, so the counts are testable.
//  Dropped (the Today screen never read them): archived projects, projects with overdue tasks,
//  tasks by priority, notes this week, the recent notes list, and the empty snapshot.
//

import Foundation

/// What the Today screen counts.
public nonisolated struct TodaySnapshot {
    /// Open tasks by list, the sidebar's counts.
    public let tasks: TaskBadges
    /// Dev health, the sidebar's counts.
    public let dev: DevBadges
    /// Captures waiting to be sorted.
    public let capturesWaiting: Int
    /// Live projects that aren't archived, in their sidebar order.
    public let activeProjects: [Project]
    /// Live tasks that aren't done.
    public let openTasks: [UserTask]

    public init(projects: [Project], tasks: [UserTask], captures: [Capture], plans: [BuildPlan],
                issues: [IssueLog], decisions: [Decision], releases: [Release], devTasks: [DevTask],
                now: Date = .now, calendar: Calendar = .current) {
        self.tasks = TaskBadges(tasks: tasks, now: now, calendar: calendar)
        self.dev = DevBadges(plans: plans, issues: issues, decisions: decisions, releases: releases, devTasks: devTasks)
        self.capturesWaiting = Capture.waiting(captures).count
        self.activeProjects = projects
            .filter { !$0.isInTrash && !$0.isArchived }
            .sorted(by: Self.sidebarOrder)
        self.openTasks = tasks.filter { !$0.isInTrash && !$0.isCompleted }
    }

    /// The sidebar's order: position, then title, then id, so every device agrees.
    static func sidebarOrder(_ lhs: Project, _ rhs: Project) -> Bool {
        if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
        let byTitle = lhs.title.localizedStandardCompare(rhs.title)
        if byTitle != .orderedSame { return byTitle == .orderedAscending }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}
