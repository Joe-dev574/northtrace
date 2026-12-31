//
//  BuildPlan+Editing.swift
//  Core
//
//  Editing a plan, its tasks and its phases from the Mac's plan screen (Phase 8, file 91),
//  taken out of Helix 1's BuildPlanDetailView.swift. Changes from Helix:
//  - One function per edit, each stamping what it changed once. Helix bound the fields to the
//    model and stamped the plan from twelve `onChange` handlers, so editing a task's title or
//    tech-debt flag never stamped the task.
//  - A blank reference (commit, pull request, ticket) is stored as `nil`, trimmed.
//  - A promoted task is made in one place and belongs to the plan's project. Helix also pushed
//    it to Apple Reminders at once; NorthTrace sends a task only when it's chosen
//    (decision 9B6D0BA6), from the task's own screen.
//  - Phases (decision F46BF1A1) are made, renamed, specified, reordered and removed here.
//    Only upcoming phases move, so the order of phases already built never changes.
//

import Foundation
import SwiftData

extension BuildPlan {

    /// A new plan (Shaping) titled `title` (trimmed), started from `template` and optionally in
    /// `project`; `nil` for a blank title (file 92). What and Why are written in as typed; the
    /// template only adds its starter text to the sections that take it (decision 62563E70).
    @MainActor
    public static func makeNew(titled title: String, what: String = "", why: String = "",
                               template: BuildPlanTemplate = .blank, project: Project? = nil,
                               context: ModelContext) -> BuildPlan? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let plan = BuildPlan(title: trimmed)
        context.insert(plan)
        plan.apply(template)
        plan.setText(what.trimmingCharacters(in: .whitespacesAndNewlines), for: .what)
        plan.setText(why.trimmingCharacters(in: .whitespacesAndNewlines), for: .why)
        if let project { plan.assign(to: project) }
        return plan
    }

    public func rename(to newTitle: String, at date: Date = .now) {
        guard newTitle != title else { return }
        title = newTitle
        touch(at: date)
    }

    /// The text of `section`.
    public func text(for section: PlanSection) -> String { text(of: section) }

    public func setText(_ value: String, of section: PlanSection, at date: Date = .now) {
        guard value != text(of: section) else { return }
        setText(value, for: section)
        touch(at: date)
    }

    public func setLearnings(_ value: String, at date: Date = .now) {
        guard value != learnings else { return }
        learnings = value
        touch(at: date)
    }

    public func setTargetShipDate(_ target: Date?, at date: Date = .now) {
        guard target != targetShipDate else { return }
        targetShipDate = target
        touch(at: date)
    }

    // MARK: - References

    /// A link from the plan to the outside world.
    public enum Reference: CaseIterable, Sendable {
        case commit
        case pullRequest
        case ticket
    }

    public func reference(_ kind: Reference) -> String? {
        switch kind {
        case .commit:      commitHash
        case .pullRequest: prURL
        case .ticket:      externalTicketURL
        }
    }

    /// Sets a reference, trimmed; blank clears it.
    public func setReference(_ kind: Reference, to value: String, at date: Date = .now) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let stored: String? = trimmed.isEmpty ? nil : trimmed
        guard stored != reference(kind) else { return }
        switch kind {
        case .commit:      commitHash = stored
        case .pullRequest: prURL = stored
        case .ticket:      externalTicketURL = stored
        }
        touch(at: date)
    }

    /// The web address of a reference, when it's one (`http` or `https`).
    public func referenceURL(_ kind: Reference) -> URL? {
        guard let text = reference(kind), let url = URL(string: text),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        return url
    }

    // MARK: - Lists for the plan screen (live items only)

    /// Live tasks: open ones first, each group in plan order.
    public var sortedTasks: [DevTask] {
        (tasks ?? []).filter { !$0.isInTrash }.sorted { lhs, rhs in
            lhs.isCompleted != rhs.isCompleted ? !lhs.isCompleted : lhs.sortIndex < rhs.sortIndex
        }
    }

    /// Live related notes, most recently edited first.
    public var liveRelatedNotes: [Note] {
        (relatedNotes ?? []).filter { !$0.isInTrash }.sorted { $0.updatedAt > $1.updatedAt }
    }

    /// Live decisions made in this plan, newest first.
    public var liveDecisions: [Decision] {
        (decisions ?? []).filter { !$0.isInTrash }.sorted { $0.decidedAt > $1.decidedAt }
    }

    /// Live issues found during this plan, most severe first, then newest.
    public var liveIssues: [IssueLog] {
        (issues ?? []).filter { !$0.isInTrash }.sorted { lhs, rhs in
            lhs.severity != rhs.severity ? lhs.severity < rhs.severity : lhs.createdAt > rhs.createdAt
        }
    }

    /// Live child plans, oldest first.
    public var liveChildren: [BuildPlan] {
        (children ?? []).filter { !$0.isInTrash }.sorted { $0.createdAt < $1.createdAt }
    }

    /// The plans this one could be put under: live, not itself and not below it.
    public func parentCandidates(from plans: [BuildPlan]) -> [BuildPlan] {
        plans.filter { $0 !== self && !$0.isInTrash && !$0.isDescendant(of: self) }
    }

    // MARK: - Tasks

    /// A new task titled `title` (trimmed) at the end of the plan, in `phase` when given;
    /// `nil` for a blank title.
    @MainActor
    @discardableResult
    public func makeTask(titled title: String, in phase: PlanPhase? = nil, context: ModelContext) -> DevTask? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let task = DevTask(title: trimmed)
        context.insert(task)
        addTask(task)
        if let phase, phase.plan === self { phase.addTask(task) }
        return task
    }

    // MARK: - Phases

    /// A new upcoming phase titled `title` (trimmed) after the others; `nil` for a blank title.
    @MainActor
    @discardableResult
    public func makePhase(titled title: String, context: ModelContext) -> PlanPhase? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let phase = PlanPhase(title: trimmed)
        context.insert(phase)
        addPhase(phase)
        return phase
    }

    /// `true` when `phase` can move one place earlier (`-1`) or later (`+1`): both it and the
    /// phase it swaps with are upcoming.
    public func canMovePhase(_ phase: PlanPhase, by offset: Int) -> Bool {
        let phases = sortedPhases
        guard let index = phases.firstIndex(where: { $0 === phase }), phases.indices.contains(index + offset),
              offset != 0 else { return false }
        return phase.status == .upcoming && phases[index + offset].status == .upcoming
    }

    /// Swaps an upcoming phase with its upcoming neighbour; does nothing otherwise.
    public func movePhase(_ phase: PlanPhase, by offset: Int, at date: Date = .now) {
        guard canMovePhase(phase, by: offset) else { return }
        let phases = sortedPhases
        guard let index = phases.firstIndex(where: { $0 === phase }) else { return }
        let other = phases[index + offset]
        (phase.sortIndex, other.sortIndex) = (other.sortIndex, phase.sortIndex)
        phase.touch(at: date)
        other.touch(at: date)
        touch(at: date)
    }

    /// Takes a phase out of the plan (to the Trash, purged with the rest); its tasks stay in
    /// the plan without a phase. Undo brings it back.
    public func removePhase(_ phase: PlanPhase, at date: Date = .now) {
        guard phase.plan === self, !phase.isInTrash else { return }
        for task in phase.tasks ?? [] { phase.removeTask(task) }
        phase.moveToTrash(at: date)
        touch(at: date)
    }
}

extension DevTask {

    public func rename(to newTitle: String, at date: Date = .now) {
        guard newTitle != title else { return }
        title = newTitle
        touch(at: date)
        mirrorOntoPromotedTask(at: date)
    }

    public func setTechDebt(_ flagged: Bool, at date: Date = .now) {
        guard flagged != isTechDebt else { return }
        isTechDebt = flagged
        touch(at: date)
    }

    /// Sets the details, trimmed; blank details are stored as none.
    public func setDetails(_ text: String, at date: Date = .now) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let stored: String? = trimmed.isEmpty ? nil : trimmed
        guard stored != details else { return }
        details = stored
        touch(at: date)
    }

    /// Ticks or unticks the task, and copies the change onto its promoted task.
    public func toggleCompletion(at date: Date = .now) {
        if isCompleted { reopen(at: date) } else { complete(at: date) }
        mirrorOntoPromotedTask(at: date)
    }

    /// Makes a full task from this one (in the plan's project) and links them, unless it
    /// already has a live promoted task. Returns the full task.
    @MainActor
    @discardableResult
    public func promoteToNewTask(context: ModelContext) -> UserTask? {
        if let existing = livePromotedTask { return existing }
        guard let task = UserTask.makeNew(titled: title, in: .all, project: buildPlan?.project,
                                          context: context) else { return nil }
        promote(to: task)
        return task
    }
}

extension PlanPhase {

    public func rename(to newTitle: String, at date: Date = .now) {
        guard newTitle != title else { return }
        title = newTitle
        touch(at: date)
    }

    public func setGoal(_ value: String, at date: Date = .now) {
        guard value != goal else { return }
        goal = value
        touch(at: date)
    }

    public func setDoneWhen(_ value: String, at date: Date = .now) {
        guard value != doneWhen else { return }
        doneWhen = value
        touch(at: date)
    }
}
