//
//  IssueListing.swift
//  Core
//
//  Which issues the issue list shows, and in which groups (Phase 8, file 88), taken out of
//  Helix 1's IssueLogView.swift so it's tested. Changes from Helix:
//  - Trashed issues are never shown; Helix's list showed every issue in the store.
//  - The search is the other lists' (every word, any order, any case or accent, in the title,
//    notes and resolution); Helix's issue search matched one phrase.
//  - Resolved issues are listed most recently resolved first; Helix left them in creation order.
//  - Ties fall back to the id, so the order doesn't change between redraws.
//

import Foundation

public nonisolated enum IssueListing {

    /// What the list is narrowed to.
    public struct Filter: Equatable, Sendable {
        public var projectID: UUID?
        public var showsResolved = false
        public var techDebtOnly = false
        public var query = ""

        public init(projectID: UUID? = nil, showsResolved: Bool = false, techDebtOnly: Bool = false, query: String = "") {
            self.projectID = projectID
            self.showsResolved = showsResolved
            self.techDebtOnly = techDebtOnly
            self.query = query
        }
    }

    /// The list's groups, in the order they're shown.
    public struct Groups: Equatable {
        public var open: [IssueLog] = []
        public var investigating: [IssueLog] = []
        public var resolved: [IssueLog] = []

        public var isEmpty: Bool { open.isEmpty && investigating.isEmpty && resolved.isEmpty }
    }

    /// The issues `filter` lets through, grouped by status: Open and Investigating most severe
    /// first, then newest; Resolved (only when shown) most recently resolved first.
    public static func groups(_ issues: [IssueLog], filter: Filter) -> Groups {
        let words = filter.query.split(whereSeparator: \.isWhitespace).map(String.init)
        let shown = issues.filter { issue in
            guard !issue.isInTrash else { return false }
            if let projectID = filter.projectID {
                let inProject = issue.project?.id == projectID || issue.plan?.project?.id == projectID
                if !inProject { return false }
            }
            if filter.techDebtOnly, !issue.isTechDebt { return false }
            if !filter.showsResolved, issue.status == .resolved { return false }
            let text = [issue.title, issue.notes, issue.resolution].joined(separator: "\n")
            return words.allSatisfy { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
        func bySeverity(_ lhs: IssueLog, _ rhs: IssueLog) -> Bool {
            if lhs.severity != rhs.severity { return lhs.severity < rhs.severity }
            if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        return Groups(
            open: shown.filter { $0.status == .open }.sorted(by: bySeverity),
            investigating: shown.filter { $0.status == .investigating }.sorted(by: bySeverity),
            resolved: shown.filter { $0.status == .resolved }.sorted { lhs, rhs in
                let left = lhs.resolvedAt ?? lhs.updatedAt, right = rhs.resolvedAt ?? rhs.updatedAt
                return left != right ? left > right : lhs.id.uuidString < rhs.id.uuidString
            }
        )
    }
}
