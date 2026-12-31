//
//  ShipReadiness.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 31). Changes from Helix:
//  - `nextStep` is a fact (`NextStep.tasksLeft(3)`), not an English sentence with hand-built
//    plurals ("1 task left" / "3 tasks left"); screens and the connector word it.
//  - Missing sections are `PlanSection` values taken from the plan's own gate
//    (`missingRequiredSections`). Helix passed the English labels around as strings and worked
//    the list out again by filtering `emptySections`, a third copy of the required-sections rule.
//  - Unfinished plan phases hold up shipping (decision F46BF1A1).
//  - Trashed tasks and issues don't count; issues are listed most severe, then newest, first.
//

import Foundation

/// What's still open on a Build Plan: the "Ready to ship?" sheet and the one-line next step.
/// Built from plain values, so it's testable without a database.
public nonisolated struct ShipReadiness: Equatable, Sendable {

    public struct OpenIssue: Equatable, Sendable {
        public let title: String
        public let severity: IssueSeverity

        public init(title: String, severity: IssueSeverity) {
            self.title = title
            self.severity = severity
        }
    }

    /// The single most useful next step, most blocking first. Screens word it.
    public enum NextStep: Equatable, Sendable {
        case fillIn(PlanSection)
        case criticalIssues(Int)
        case highIssues(Int)
        /// Plan phases not done yet (decision F46BF1A1).
        case phasesLeft(Int)
        case openQuestions(Int)
        case tasksLeft(Int)
        case openIssues(Int)
        case readyToShip
    }

    /// Titles of plan tasks not yet completed.
    public let openTasks: [String]
    /// Linked issues that aren't resolved, most severe first.
    public let openIssues: [OpenIssue]
    /// Open-question lines not marked answered with `- [x]`.
    public let openQuestions: [String]
    /// "Done when" lines, shown as tick boxes in the sheet.
    public let doneCriteria: [String]
    /// Required sections still blank.
    public let missingSections: [PlanSection]
    /// Names of the plan's phases that aren't done, in order.
    public let unfinishedPhases: [String]

    public init(
        openTasks: [String],
        openIssues: [OpenIssue],
        openQuestionsText: String,
        doneCriteriaText: String,
        missingSections: [PlanSection] = [],
        unfinishedPhases: [String] = []
    ) {
        self.openTasks = openTasks
        // `sorted` is stable, so issues of one severity keep the order they came in.
        self.openIssues = openIssues.sorted { $0.severity < $1.severity }
        self.openQuestions = Self.lines(in: openQuestionsText, droppingAnswered: true)
        self.doneCriteria = Self.lines(in: doneCriteriaText, droppingAnswered: false)
        self.missingSections = missingSections
        self.unfinishedPhases = unfinishedPhases
    }

    /// `true` when nothing is left open: the sheet's Ship button becomes the default.
    public var isClear: Bool {
        openTasks.isEmpty && openIssues.isEmpty && openQuestions.isEmpty && missingSections.isEmpty
            && unfinishedPhases.isEmpty
    }

    /// Whether the plan can ship at all: its required sections are filled in and every phase is
    /// done (`BuildPlan.ship()` refuses otherwise). Open tasks, issues and questions only warn.
    public var canShip: Bool { missingSections.isEmpty && unfinishedPhases.isEmpty }

    /// Open issues rated Critical or High.
    public var urgentIssues: [OpenIssue] {
        openIssues.filter { $0.severity <= .high }
    }

    public var nextStep: NextStep {
        if let section = missingSections.first { return .fillIn(section) }
        let critical = openIssues.filter { $0.severity == .critical }.count
        if critical > 0 { return .criticalIssues(critical) }
        let high = openIssues.filter { $0.severity == .high }.count
        if high > 0 { return .highIssues(high) }
        if !unfinishedPhases.isEmpty { return .phasesLeft(unfinishedPhases.count) }
        if !openQuestions.isEmpty { return .openQuestions(openQuestions.count) }
        if !openTasks.isEmpty { return .tasksLeft(openTasks.count) }
        if !openIssues.isEmpty { return .openIssues(openIssues.count) }
        return .readyToShip
    }

    // MARK: - Line parsing

    /// Splits free text into list items: strips bullet, number and checkbox markers and drops
    /// blank lines. With `droppingAnswered`, lines marked `- [x]` (either case) count as
    /// answered and are left out.
    public static func lines(in text: String, droppingAnswered: Bool) -> [String] {
        text.components(separatedBy: .newlines).compactMap { raw in
            var line = raw.trimmingCharacters(in: .whitespaces)
            for bullet in ["- ", "* ", "• "] where line.hasPrefix(bullet) {
                line = String(line.dropFirst(bullet.count))
                break
            }
            if let range = line.range(of: #"^\d+[.)]\s+"#, options: .regularExpression) {
                line.removeSubrange(range)
            }
            let lower = line.lowercased()
            if lower.hasPrefix("[x]") {
                if droppingAnswered { return nil }
                line = String(line.dropFirst(3))
            } else if lower.hasPrefix("[ ]") {
                line = String(line.dropFirst(3))
            }
            line = line.trimmingCharacters(in: .whitespaces)
            return line.isEmpty ? nil : line
        }
    }
}

nonisolated extension ShipReadiness {
    /// The readiness of `plan`: its open tasks and issues (skipping the Trash), its open
    /// questions, and the required sections its ship gate still needs.
    public init(plan: BuildPlan) {
        self.init(
            openTasks: (plan.tasks ?? [])
                .filter { !$0.isCompleted && !$0.isInTrash }
                .sorted { $0.sortIndex < $1.sortIndex }
                .map(\.title),
            openIssues: plan.openIssues
                .sorted(by: IssueLog.severityThenNewest)
                .map { OpenIssue(title: $0.title, severity: $0.severity) },
            openQuestionsText: plan.openQuestions,
            doneCriteriaText: plan.doneWhen,
            missingSections: plan.missingRequiredSections,
            unfinishedPhases: plan.sortedPhases.filter { $0.status != .done }.map(\.title)
        )
    }
}
