//
//  BuildPlan+Progress.swift
//  Core
//
//  Progress, completeness, dates and search, ported from Helix 1's BuildPlan.swift (Phase 2,
//  file 23). Changes from Helix:
//  - Completeness, the stage gates and the "missing" nudge all use `PlanSection.required`.
//  - The model returns facts, not sentences: `ShipTarget` and `buildDays` instead of "Overdue
//    by 3d" / "1 day"; screens word them, with plurals and translation. Dates are passed in.
//  - `rolledUpProgress` stops if sync has made a parent loop (Helix recursed forever).
//  - Trashed tasks and issues don't count; search also covers learnings.
//

import Foundation

extension BuildPlan {

    // MARK: - Sections

    func text(of section: PlanSection) -> String {
        switch section {
        case .context:       context
        case .what:          what
        case .why:           why
        case .openQuestions: openQuestions
        case .doneWhen:      doneWhen
        case .risks:         risks
        }
    }

    /// Sections with nothing in them, in screen order.
    public var emptySections: [PlanSection] {
        PlanSection.allCases.filter { text(of: $0).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// Required sections still empty; the screen turns this into "Missing: …".
    public var missingRequiredSections: [PlanSection] {
        emptySections.filter(\.isRequired)
    }

    /// A title plus every required section: the gate for Building and Shipping.
    public var isMinimallyComplete: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && missingRequiredSections.isEmpty
    }

    // MARK: - Progress

    private var liveTasks: [DevTask] { (tasks ?? []).filter { !$0.isInTrash } }

    public var openTaskCount: Int { liveTasks.filter { !$0.isCompleted }.count }

    /// 0–1: required sections count 30%, tasks 70%. With no tasks, sections count for all of it.
    public var progress: Double {
        let required = PlanSection.required.count
        let sectionRatio = Double(required - missingRequiredSections.count) / Double(required)
        let live = liveTasks
        guard !live.isEmpty else { return sectionRatio }
        let taskRatio = Double(live.filter(\.isCompleted).count) / Double(live.count)
        return sectionRatio * 0.30 + taskRatio * 0.70
    }

    /// For a plan with phases: its own progress 30%, the average of its phases 70%.
    public var rolledUpProgress: Double {
        rolledUpProgress(visited: [])
    }

    private func rolledUpProgress(visited: Set<ObjectIdentifier>) -> Double {
        let me = ObjectIdentifier(self)
        let phases = (children ?? []).filter { !$0.isInTrash }
        guard !visited.contains(me), !phases.isEmpty else { return progress }
        let seen = visited.union([me])
        let average = phases.map { $0.rolledUpProgress(visited: seen) }.reduce(0, +) / Double(phases.count)
        return progress * 0.30 + average * 0.70
    }

    public var isEpic: Bool { !(children ?? []).filter { !$0.isInTrash }.isEmpty }
    public var isPhase: Bool { parent != nil }

    // MARK: - Dates

    /// Where the target ship date stands. `nil` with no target, or once shipped.
    public enum ShipTarget: Equatable, Sendable {
        case overdue(days: Int)
        case today
        case tomorrow
        /// Two to six days away.
        case inDays(Int)
        /// A week or more away.
        case on(Date)
    }

    public func shipTarget(now: Date = .now, calendar: Calendar = .current) -> ShipTarget? {
        guard let targetShipDate, status != .shipped else { return nil }
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: targetShipDate)
        ).day ?? 0
        switch days {
        case ..<0:  return .overdue(days: -days)
        case 0:     return .today
        case 1:     return .tomorrow
        case 2...6: return .inDays(days)
        default:    return .on(targetShipDate)
        }
    }

    /// `true` when the target ship date is before today and the plan hasn't shipped.
    public func isOverdue(now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard let targetShipDate, status != .shipped else { return false }
        return targetShipDate < calendar.startOfDay(for: now)
    }

    /// Whole days from creation to shipping; `nil` until shipped.
    public var buildDays: Int? {
        guard let shippedAt else { return nil }
        return max(0, Int(shippedAt.timeIntervalSince(createdAt) / 86_400))
    }

    // MARK: - Issues and search

    /// Open or investigating issues linked to the plan, skipping the Trash.
    public var openIssues: [IssueLog] {
        (issues ?? []).filter { $0.status.isOpen && !$0.isInTrash }
    }

    /// Every word of `query` in the title, any section or the learnings (`TextSearch`).
    public func matches(query: String) -> Bool {
        TextSearch.matches(query, in: [title, learnings] + PlanSection.allCases.map(text(of:)))
    }
}
