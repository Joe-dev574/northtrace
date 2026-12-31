//
//  PlanNextAction.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 32; decision C68F0C05). Changes from Helix:
//  - The action carries a fact (`Label`), not an English title with hand-built plurals
//    ("3 tasks left", "Finish hardening (6/7)"); screens and the connector word it.
//  - Hardening progress counts checklist tasks by their `HardeningCheck` key. Helix matched
//    titles against the English checklist text (see HardeningCheck.swift).
//  - `missingRequiredSections` is the plan's own gate list (file 23); Helix defined it here a
//    second time by filtering `emptySections`.
//  - Phase-aware (decision F46BF1A1): a Building plan with phases says Start / Finish Phase N
//    before loose tasks, and can't move to Hardening until every phase is done.
//  - `performStageChange` takes the undo manager from its caller; NorthTrace's undo router
//    (Phase 4) passes the app's. The action names are translatable.
//

import Foundation

/// The single stage-aware answer to "what do I do next?" on a Build Plan. `ShipReadiness`
/// says what's still open; this adds the stage, so an Idea says "Start shaping" and a finished
/// Building plan says "Move to Hardening" rather than "Ready to ship". Pure values in, pure
/// values out; transitions still go through the plan's own stage functions and gates.
public nonisolated struct PlanNextAction: Equatable, Sendable {

    /// Where a "go to" action takes the person on the plan screen.
    public enum Place: Hashable, Sendable {
        case section(PlanSection)
        case tasks
        case issues
        /// A plan phase (its spec, checklist and tasks).
        case phase(UUID)
    }

    /// The stage changes a next action can make.
    public enum StageChange: Equatable, Sendable {
        case startShaping
        case startBuilding
        case resumeBuilding
        case moveToHardening
        case startPhase(UUID)
        case completePhase(UUID)

        /// The undo step's name ("Undo Start Building").
        public var actionName: String {
            switch self {
            case .startShaping:    String(localized: "Start Shaping", bundle: .module)
            case .startBuilding:   String(localized: "Start Building", bundle: .module)
            case .resumeBuilding:  String(localized: "Resume Building", bundle: .module)
            case .moveToHardening: String(localized: "Move to Hardening", bundle: .module)
            case .startPhase:      String(localized: "Start Phase", bundle: .module)
            case .completePhase:   String(localized: "Finish Phase", bundle: .module)
            }
        }
    }

    public enum Kind: Equatable, Sendable {
        case change(StageChange)
        /// Opens the "Ready to ship?" check; never ships directly.
        case shipIt
        /// Work is left; the action scrolls to it.
        case go(Place)
    }

    /// What the button says, as a fact. Screens word it, with plurals.
    public enum Label: Equatable, Sendable {
        case startShaping
        case startBuilding
        case resumeBuilding
        case moveToHardening
        case shipIt
        case fillIn(PlanSection)
        case criticalIssues(Int)
        case highIssues(Int)
        case openQuestions(Int)
        case tasksLeft(Int)
        case finishHardening(done: Int, total: Int)
        case openIssues(Int)
        /// Phase `number` needs its Goal and Done when before it can start.
        case writePhaseSpec(number: Int)
        case startPhase(number: Int)
        /// Phase `number` is current and its checkpoint isn't clear yet.
        case finishPhase(number: Int)
        /// Phase `number`'s checkpoint is clear: mark it done.
        case completePhase(number: Int)
    }

    /// Where the plan's phases stand, for `make`. Built by `BuildPlan.phaseStep`.
    public enum PhaseStep: Equatable, Sendable {
        /// Phase `number` is current; `isClear` when its checkpoint passes.
        case current(id: UUID, number: Int, isClear: Bool)
        /// Phase `number` is next; `hasSpec` when its Goal and Done when are written.
        case next(id: UUID, number: Int, hasSpec: Bool)
    }

    public let label: Label
    public let kind: Kind

    public init(label: Label, kind: Kind) {
        self.label = label
        self.kind = kind
    }

    /// `true` when the action changes the plan's stage.
    public var isStageChange: Bool {
        if case .change = kind { return true }
        return false
    }

    /// The next action for a plan in `status`, or `nil` for a shipped plan (Reopen stays in
    /// the stage menu; it isn't a nudge).
    ///
    /// - Parameters:
    ///   - missing: required sections still blank, in document order.
    ///   - readiness: what's still open on the plan.
    ///   - hardening: checklist progress, if the plan has the checklist.
    public static func make(
        status: BuildStatus,
        missing: [PlanSection],
        readiness: ShipReadiness,
        hardening: (done: Int, total: Int)? = nil,
        phase: PhaseStep? = nil
    ) -> PlanNextAction? {
        let fill = missing.first.map { PlanNextAction(label: .fillIn($0), kind: .go(.section($0))) }

        switch status {
        case .shipped:
            return nil

        case .idea:
            return PlanNextAction(label: .startShaping, kind: .change(.startShaping))

        case .shaping:
            return fill ?? PlanNextAction(label: .startBuilding, kind: .change(.startBuilding))

        case .paused:
            return fill ?? PlanNextAction(label: .resumeBuilding, kind: .change(.resumeBuilding))

        case .building:
            if let fill { return fill }
            if let urgent = urgentIssues(readiness) { return urgent }
            // Phase by phase: the blueprint comes before loose tasks (decision F46BF1A1).
            switch phase {
            case .current(let id, let number, false)?:
                return PlanNextAction(label: .finishPhase(number: number), kind: .go(.phase(id)))
            case .current(let id, let number, true)?:
                return PlanNextAction(label: .completePhase(number: number), kind: .change(.completePhase(id)))
            case .next(let id, let number, false)?:
                return PlanNextAction(label: .writePhaseSpec(number: number), kind: .go(.phase(id)))
            case .next(let id, let number, true)?:
                return PlanNextAction(label: .startPhase(number: number), kind: .change(.startPhase(id)))
            case nil:
                break
            }
            if !readiness.openTasks.isEmpty {
                return PlanNextAction(label: .tasksLeft(readiness.openTasks.count), kind: .go(.tasks))
            }
            // Questions and lower-severity issues don't hold up Hardening: Hardening is where
            // they get cleared.
            return PlanNextAction(label: .moveToHardening, kind: .change(.moveToHardening))

        case .hardening:
            if let fill { return fill }
            if let urgent = urgentIssues(readiness) { return urgent }
            if !readiness.openQuestions.isEmpty {
                return PlanNextAction(label: .openQuestions(readiness.openQuestions.count), kind: .go(.section(.openQuestions)))
            }
            if !readiness.openTasks.isEmpty {
                if let hardening, hardening.done < hardening.total {
                    return PlanNextAction(label: .finishHardening(done: hardening.done, total: hardening.total), kind: .go(.tasks))
                }
                return PlanNextAction(label: .tasksLeft(readiness.openTasks.count), kind: .go(.tasks))
            }
            if !readiness.openIssues.isEmpty {
                return PlanNextAction(label: .openIssues(readiness.openIssues.count), kind: .go(.issues))
            }
            return PlanNextAction(label: .shipIt, kind: .shipIt)
        }
    }

    private static func urgentIssues(_ readiness: ShipReadiness) -> PlanNextAction? {
        let critical = readiness.openIssues.filter { $0.severity == .critical }.count
        if critical > 0 { return PlanNextAction(label: .criticalIssues(critical), kind: .go(.issues)) }
        let high = readiness.openIssues.filter { $0.severity == .high }.count
        if high > 0 { return PlanNextAction(label: .highIssues(high), kind: .go(.issues)) }
        return nil
    }
}

extension BuildPlan {

    /// The stage-aware next action for this plan; `nil` once shipped.
    public var nextAction: PlanNextAction? {
        PlanNextAction.make(
            status: status,
            missing: missingRequiredSections,
            readiness: ShipReadiness(plan: self),
            hardening: hardeningProgress,
            phase: phaseStep
        )
    }

    /// Where the phases stand: the current phase, else the next one to start, else `nil`.
    public var phaseStep: PlanNextAction.PhaseStep? {
        if let current = currentPhase, let number = current.number {
            return .current(id: current.id, number: number, isClear: current.checkpoint.isClear)
        }
        if let next = nextUpcomingPhase, let number = next.number {
            return .next(id: next.id, number: number, hasSpec: next.hasSpec)
        }
        return nil
    }

    /// Performs a stage-changing next action through the plan's own transition (so every gate
    /// still applies), as one named undo step on `undoManager`. Returns `false`, changing
    /// nothing, for actions that need the plan screen (`go` scrolls there; `shipIt` opens the
    /// "Ready to ship?" check) and when a gate refuses the change.
    @MainActor @discardableResult
    public func performStageChange(_ action: PlanNextAction, undoManager: UndoManager?, at date: Date = .now) -> Bool {
        guard case .change(let change) = action.kind else { return false }
        return UndoStep.perform(change.actionName, undoManager: undoManager) {
            apply(change, at: date)
        }
    }

    @MainActor
    private func apply(_ change: PlanNextAction.StageChange, at date: Date) -> Bool {
        switch change {
        case .startShaping:
            let before = status
            startShaping(at: date)
            return status != before
        case .startBuilding, .resumeBuilding:
            return startBuilding(at: date)
        case .moveToHardening:
            return harden(at: date)
        case .startPhase(let id):
            guard let phase = sortedPhases.first(where: { $0.id == id }) else { return false }
            return startPhase(phase, at: date)
        case .completePhase(let id):
            guard let phase = sortedPhases.first(where: { $0.id == id }) else { return false }
            return completePhase(phase, at: date)
        }
    }
}
