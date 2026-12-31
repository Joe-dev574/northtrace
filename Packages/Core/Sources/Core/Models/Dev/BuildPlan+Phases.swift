//
//  BuildPlan+Phases.swift
//  Core
//
//  New in NorthTrace (decision F46BF1A1): a plan's phases and their gates. One phase is current
//  at a time; phases run in order; a plan with phases can't harden or ship until every phase
//  is done (BuildPlan+Stages checks `phasesComplete`).
//

import Foundation

extension BuildPlan {

    /// Live phases, in order.
    public var sortedPhases: [PlanPhase] {
        (phases ?? []).filter { !$0.isInTrash }.sorted { $0.sortIndex < $1.sortIndex }
    }

    /// The phase being built now, if any.
    public var currentPhase: PlanPhase? {
        sortedPhases.first { $0.status == .current }
    }

    /// The next phase waiting to start.
    public var nextUpcomingPhase: PlanPhase? {
        sortedPhases.first { $0.status == .upcoming }
    }

    /// `true` when the plan has no phases or every live phase is done.
    public var phasesComplete: Bool {
        sortedPhases.allSatisfy { $0.status == .done }
    }

    /// Adds a phase after the existing ones.
    public func addPhase(_ phase: PlanPhase) {
        guard !(phases ?? []).contains(where: { $0 === phase }) else { return }
        phase.plan?.phases?.removeAll { $0 === phase }
        phase.sortIndex = ((phases ?? []).map(\.sortIndex).max() ?? -1) + 1
        modelContext?.insert(phase)
        phase.plan = self
        phases.append(phase)
        touch()
    }

    // MARK: - Gates

    /// Why a phase can't start yet. A fact: screens word it.
    public enum PhaseStartBlock: Equatable, Sendable {
        /// The phase's Goal or Done when is still blank.
        case missingSpec
        /// Another phase is current; finish it first.
        case anotherPhaseIsCurrent
        /// An earlier phase isn't done.
        case earlierPhaseNotDone
        /// The phase has already started or finished.
        case notUpcoming
    }

    /// `nil` when `phase` can start now.
    public func startBlock(for phase: PlanPhase) -> PhaseStartBlock? {
        guard phase.status == .upcoming else { return .notUpcoming }
        guard phase.hasSpec else { return .missingSpec }
        if let current = currentPhase, current !== phase { return .anotherPhaseIsCurrent }
        let earlier = sortedPhases.prefix { $0 !== phase }
        guard earlier.allSatisfy({ $0.status == .done }) else { return .earlierPhaseNotDone }
        return nil
    }

    /// Starts `phase` when its gate allows. Returns `false`, changing nothing, otherwise.
    @discardableResult
    public func startPhase(_ phase: PlanPhase, at date: Date = .now) -> Bool {
        guard phase.plan === self, startBlock(for: phase) == nil else { return false }
        phase.statusRawValue = PhaseStatus.current.rawValue
        phase.startedAt = date
        phase.touch(at: date)
        touch(at: date)
        return true
    }

    /// Finishes the current `phase` when its checkpoint is clear (spec written, every Done-when
    /// item ticked, every task done). Returns `false`, changing nothing, otherwise. The next
    /// phase is started separately.
    @discardableResult
    public func completePhase(_ phase: PlanPhase, at date: Date = .now) -> Bool {
        guard phase.plan === self, phase.status == .current, phase.checkpoint.isClear else { return false }
        phase.statusRawValue = PhaseStatus.done.rawValue
        phase.completedAt = date
        phase.touch(at: date)
        touch(at: date)
        return true
    }

    /// Puts a done phase back to current (work found after its checkpoint), when no other phase
    /// is current. Later phases keep their status.
    @discardableResult
    public func reopenPhase(_ phase: PlanPhase, at date: Date = .now) -> Bool {
        guard phase.plan === self, phase.status == .done, currentPhase == nil else { return false }
        phase.statusRawValue = PhaseStatus.current.rawValue
        phase.completedAt = nil
        phase.touch(at: date)
        touch(at: date)
        return true
    }
}
