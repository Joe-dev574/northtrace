//
//  DevHome.swift
//  Core
//
//  The lists behind Dev Home's cards and its search (Phase 8, file 97), taken out of Helix 1's
//  DevHomeView.swift so they're tested. The pipeline and "Needs attention" rules are
//  DevAttention.swift (file 33). Changes from Helix:
//  - Every list leaves out the Trash; Helix's cards counted trashed plans, issues, decisions,
//    releases and debt.
//  - Tech debt's age buckets use `daysOpen` (calendar days, the Tech Debt list's own rule);
//    Helix divided seconds by 86,400 here and used another age on the rows.
//  - "Recent decisions" are the decisions in effect, newest first; Helix counted every decision
//    ever made, replaced and withdrawn ones too, under "Recent".
//  - The search matches every word, like the other lists; Helix matched one phrase.
//

import Foundation

public nonisolated enum DevHome {

    /// Building and Hardening plans, most recently edited first.
    public static func activePlans(_ plans: [BuildPlan]) -> [BuildPlan] {
        plans.filter { !$0.isInTrash && $0.status.isInProgress }.sorted { $0.updatedAt > $1.updatedAt }
    }

    /// One release per project: its newest version not yet released. Releases in no project
    /// are listed one by one.
    public static func releasesInProgress(_ releases: [Release]) -> [Release] {
        var seen = Set<UUID>()
        return releases
            .filter { !$0.isInTrash && $0.releasedAt == nil }
            .sorted(by: Release.newestFirst)
            .filter { release in
                guard let project = release.project, !project.isInTrash else { return true }
                return seen.insert(project.id).inserted
            }
    }

    /// Released versions, most recently released first.
    public static func recentlyReleased(_ releases: [Release]) -> [Release] {
        releases
            .filter { !$0.isInTrash && $0.releasedAt != nil }
            .sorted { ($0.releasedAt ?? .distantPast) > ($1.releasedAt ?? .distantPast) }
    }

    /// Plans with something written under Learnings, most recently shipped or edited first.
    public static func plansWithLearnings(_ plans: [BuildPlan]) -> [BuildPlan] {
        plans
            .filter { !$0.isInTrash && !$0.learnings.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { ($0.shippedAt ?? $0.updatedAt) > ($1.shippedAt ?? $1.updatedAt) }
    }

    /// Open and investigating issues, most severe first, then oldest.
    public static func openIssues(_ issues: [IssueLog]) -> [IssueLog] {
        issues.filter { !$0.isInTrash && $0.status.isOpen }.sorted { lhs, rhs in
            lhs.severity != rhs.severity ? lhs.severity < rhs.severity : lhs.createdAt < rhs.createdAt
        }
    }

    /// Decisions in effect, newest first.
    public static func decisionsInEffect(_ decisions: [Decision]) -> [Decision] {
        decisions.filter { !$0.isInTrash && $0.status == .inEffect }.sorted { $0.decidedAt > $1.decidedAt }
    }

    /// `true` when there's nothing in the Dev module yet (the Trash aside).
    public static func isEmpty(plans: [BuildPlan], issues: [IssueLog], decisions: [Decision], releases: [Release]) -> Bool {
        plans.allSatisfy(\.isInTrash) && issues.allSatisfy(\.isInTrash)
            && decisions.allSatisfy(\.isInTrash) && releases.allSatisfy(\.isInTrash)
    }

    // MARK: - Tech debt

    /// How old the open tech debt is: under a week, one to four weeks, and older.
    public struct DebtAges: Equatable, Sendable {
        public var fresh = 0
        public var aging = 0
        public var stale = 0
    }

    public static let freshDays = 7
    public static let staleDays = 30

    public static func debtAges(_ items: [any DebtSurfaceable], now: Date = .now, calendar: Calendar = .current) -> DebtAges {
        var ages = DebtAges()
        for item in items where item.isDebtOpen {
            switch item.daysOpen(now: now, calendar: calendar) {
            case ..<freshDays: ages.fresh += 1
            case ..<staleDays: ages.aging += 1
            default: ages.stale += 1
            }
        }
        return ages
    }

    // MARK: - Search

    /// Dev items matching every word of a search.
    public struct SearchResults {
        public var plans: [BuildPlan] = []
        public var issues: [IssueLog] = []
        public var decisions: [Decision] = []
        public var releases: [Release] = []

        public var isEmpty: Bool { plans.isEmpty && issues.isEmpty && decisions.isEmpty && releases.isEmpty }
    }

    /// Live plans, issues, decisions and releases matching every word of `query` (each in its
    /// own fields; releases include their App Review notes), each kind in its usual order.
    public static func search(_ query: String, plans: [BuildPlan], issues: [IssueLog],
                              decisions: [Decision], releases: [Release]) -> SearchResults {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return SearchResults() }
        func hit(_ matches: (String) -> Bool) -> Bool { words.allSatisfy(matches) }
        return SearchResults(
            plans: plans.filter { !$0.isInTrash && hit($0.matches(query:)) }.sorted { $0.updatedAt > $1.updatedAt },
            issues: issues.filter { !$0.isInTrash && hit($0.matches(query:)) }.sorted { $0.createdAt > $1.createdAt },
            decisions: decisions.filter { !$0.isInTrash && hit($0.matches(query:)) }.sorted { $0.decidedAt > $1.decidedAt },
            releases: releases.filter { !$0.isInTrash && hit($0.matches(query:)) }.sorted(by: Release.newestFirst)
        )
    }
}
