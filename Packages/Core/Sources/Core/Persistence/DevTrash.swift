//
//  DevTrash.swift
//  Core
//
//  Moving Dev items to the Trash (Phase 8, file 96), the rework of Helix 1's
//  Views/Dev/DevDeletion.swift. Helix deleted a plan, issue, decision or release for good and
//  rebuilt it from a snapshot to undo (about 300 lines of snapshots, which missed fields added
//  later). NorthTrace's soft delete makes all of that unnecessary: moving to the Trash sets
//  `deletedAt`, Undo and Restore clear it, and the purge removes it after 7 days. What stays
//  from Helix is the confirmation and what it says, as facts here (`DevTrashSummary`) that the
//  screen words.
//  Changes from Helix:
//  - A plan takes its live tasks with it (decision 9CE7EC8C) and comes back with them; a plan
//    task alone in the Trash is listed under the plan when it went with it.
//  - A release's checklist and App Review records stay with it (they're its parts and are
//    only removed when it's purged); its plans and issues are untouched until then.
//  - Counts leave out the Trash; Helix counted trashed tasks and issues too.
//

import Foundation

/// What moving a Dev item to the Trash takes with it, for the confirmation. A fact: screens
/// word it.
public nonisolated enum DevTrashSummary: Equatable, Sendable {
    /// A plan and its live tasks; its issues, decisions, notes, smaller plans and release stay.
    case plan(tasks: Int)
    /// An issue; its plan, project, release and decision stay.
    case issue
    /// A decision; the issues it resolved and its plan stay.
    case decision(resolvedIssues: Int)
    /// A release with its checklist and App Review records; its plans and issues stay.
    case release(checklistItems: Int, reviews: Int)

    /// The summary for `record`, or `nil` when it isn't one of the four Dev records.
    public init?(_ record: any SyncedRecord) {
        switch record {
        case let plan as BuildPlan:
            self = .plan(tasks: (plan.tasks ?? []).filter { !$0.isInTrash }.count)
        case is IssueLog:
            self = .issue
        case let decision as Decision:
            self = .decision(resolvedIssues: decision.liveResolvedIssues.count)
        case let release as Release:
            self = .release(checklistItems: release.sortedChecklist.count, reviews: release.sortedSubmissions.count)
        default:
            return nil
        }
    }
}

public nonisolated enum DevTrash {
    /// Moves a Dev record to the Trash: a plan with its live tasks, anything else on its own.
    public static func moveToTrash(_ record: any SyncedRecord, at date: Date = .now) {
        if let plan = record as? BuildPlan {
            plan.moveToTrashWithContents(at: date)
        } else {
            record.moveToTrash(at: date)
        }
    }
}

extension BuildPlan {
    /// The tasks that went to the Trash with this plan (the same `deletedAt`).
    public var trashedContents: [any SyncedRecord] {
        guard let deletedAt else { return [] }
        return (tasks ?? []).filter { $0.deletedAt == deletedAt }
    }
}

extension DevTask {
    /// `true` when the task went to the Trash with its plan, so it's listed there.
    public var wentToTrashWithContainer: Bool {
        guard let deletedAt else { return false }
        return buildPlan?.deletedAt == deletedAt
    }
}
