//
//  SidebarBadges.swift
//  Core
//
//  Ported from the badge counts in Helix 1's SidebarView.swift, SidebarProjectRow,
//  FolderTreeView and TrashSidebarRow (Phase 4, files 47–53). The numbers beside the sidebar's
//  rows. Changes from Helix:
//  - Counts are rules here, tested, instead of computed properties inside the view.
//  - Upcoming and Overdue use the task's own rules (`isUpcoming`, `isOverdue`). Helix had three
//    Upcoming rules: the badge counted everything due tomorrow or later, the Upcoming list
//    showed the next 7 days, and `UserTask.isUpcoming` (project and dashboard counts) meant
//    "until the end of tomorrow". Now there's one: the next 7 days (`UserTask.isUpcoming`),
//    which the Upcoming list (Phase 6) uses too.
//  - Folders, projects and tags count the same thing: live notes plus open tasks. Helix's
//    folder badge counted every note, the Trash included; its project badge was documented
//    as "incomplete tasks" but counted notes too.
//  - Dates come in as parameters.
//

import Foundation

/// The task rows' counts: open, live tasks only.
public nonisolated struct TaskBadges: Equatable, Sendable {
    public var today = 0
    public var allTasks = 0
    public var upcoming = 0
    public var overdue = 0
    public var flagged = 0

    public init(today: Int = 0, allTasks: Int = 0, upcoming: Int = 0, overdue: Int = 0, flagged: Int = 0) {
        self.today = today
        self.allTasks = allTasks
        self.upcoming = upcoming
        self.overdue = overdue
        self.flagged = flagged
    }

    public init(tasks: [UserTask], now: Date = .now, calendar: Calendar = .current) {
        for task in tasks where !task.isInTrash && !task.isCompleted {
            allTasks += 1
            if let due = task.dueDate, calendar.isDate(due, inSameDayAs: now) { today += 1 }
            if task.isUpcoming(now: now, calendar: calendar) { upcoming += 1 }
            if task.isOverdue(now: now) { overdue += 1 }
            if task.isFlagged { flagged += 1 }
        }
    }

    /// The count for a task row; nil for any other section.
    public subscript(section: SidebarSection) -> Int? {
        switch section {
        case .today: today
        case .allTasks: allTasks
        case .upcoming: upcoming
        case .overdue: overdue
        case .flagged: flagged
        default: nil
        }
    }
}

/// The Dev rows' counts: what's in progress or needs attention.
public nonisolated struct DevBadges: Equatable, Sendable {
    /// Plans being shaped, built or hardened.
    public var plans = 0
    public var openIssues = 0
    /// Decisions in effect (replaced and withdrawn ones are history).
    public var decisions = 0
    /// The Tech Debt list's own count (`TechDebt.items`).
    public var techDebt = 0
    /// Releases in review or rejected: waiting on Apple, or on you.
    public var releases = 0

    public init(plans: [BuildPlan], issues: [IssueLog], decisions: [Decision], releases: [Release], devTasks: [DevTask]) {
        self.plans = plans.filter { !$0.isInTrash && $0.status.isInProgress }.count
        self.openIssues = issues.filter { !$0.isInTrash && $0.status.isOpen }.count
        self.decisions = decisions.filter { !$0.isInTrash && $0.status == .inEffect }.count
        self.techDebt = TechDebt.items(issues: issues, tasks: devTasks).count
        self.releases = releases.filter { !$0.isInTrash && $0.status.needsAttention }.count
    }

    /// The count for a Dev row; nil for any other section (Dev Home has none).
    public subscript(section: SidebarSection) -> Int? {
        switch section {
        case .plans: plans
        case .issues: openIssues
        case .decisions: decisions
        case .techDebt: techDebt
        case .releases: releases
        default: nil
        }
    }
}

/// Folder, project and tag rows: what's in them.
public nonisolated enum SidebarItemCount {

    /// Live notes plus open, live tasks.
    public static func of(notes: [Note]?, tasks: [UserTask]?) -> Int {
        (notes ?? []).filter { !$0.isInTrash }.count
            + (tasks ?? []).filter { !$0.isInTrash && !$0.isCompleted }.count
    }

    public static func of(_ folder: Folder) -> Int { of(notes: folder.notes, tasks: folder.tasks) }
    public static func of(_ project: Project) -> Int { of(notes: project.notes, tasks: project.tasks) }
    public static func of(_ tag: Tag) -> Int { of(notes: tag.notes, tasks: tag.tasks) }
}
