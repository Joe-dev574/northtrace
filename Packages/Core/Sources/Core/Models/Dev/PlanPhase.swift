//
//  PlanPhase.swift
//  Core
//
//  New in NorthTrace (decision F46BF1A1): a Build Plan is built phase by phase, like a building
//  from blueprints. Each phase has a short spec (its Goal and its own Done when) and a
//  checkpoint gate. A phase can't start until its spec is written and every earlier phase is
//  done, and it can't be finished until its Done-when items are ticked and its tasks are done.
//  The plan's gates and Next button follow the phases (BuildPlan+Phases, PlanNextAction).
//

import Foundation
import SwiftData

/// Where a phase is.
public nonisolated enum PhaseStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    // Raw values are stored. Never rename them; PlanPhaseTests locks them.
    case upcoming
    case current
    case done

    public static let defaultStatus = PhaseStatus.upcoming

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .upcoming: String(localized: "Upcoming", bundle: .module)
        case .current:  String(localized: "Current", bundle: .module)
        case .done:     String(localized: "Done", bundle: .module)
        }
    }

    public var systemImage: String {
        switch self {
        case .upcoming: "circle.dashed"
        case .current:  "circle.lefthalf.filled"
        case .done:     "checkmark.circle.fill"
        }
    }
}

/// One phase of a Build Plan: a name, a spec (Goal and Done when) and the tasks that build it.
@Model
public nonisolated final class PlanPhase: SyncedRecord {
    public var id: UUID = UUID()
    public var title: String = ""
    /// What this phase delivers, in plain words. Required before the phase can start.
    public var goal: String = ""
    /// What "done" means for this phase: one item per line, `- [x]` when met. Required before the
    /// phase can start; every item must be ticked before it can be finished.
    public var doneWhen: String = ""
    /// Position in the plan; phases run in this order.
    public var sortIndex: Int = 0
    /// The stored `PhaseStatus`. Use `status`; changes go through the plan's phase functions.
    public internal(set) var statusRawValue: String = PhaseStatus.defaultStatus.rawValue
    public internal(set) var startedAt: Date?
    public internal(set) var completedAt: Date?
    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now
    public var deletedAt: Date?

    /// The plan this phase belongs to. Set through `BuildPlan.addPhase(_:)`.
    public internal(set) var plan: BuildPlan?
    /// The plan tasks that build this phase. Set through `PlanPhase.addTask(_:)`.
    @Relationship(deleteRule: .nullify, inverse: \DevTask.phase)
    public internal(set) var tasks: [DevTask]? = []

    public init(title: String, goal: String = "", doneWhen: String = "") {
        self.title = title
        self.goal = goal
        self.doneWhen = doneWhen
    }

    public var status: PhaseStatus {
        PhaseStatus(rawValue: statusRawValue) ?? .defaultStatus
    }

    /// The phase's 1-based place among its plan's live phases, for "Phase 2".
    public var number: Int? {
        plan?.sortedPhases.firstIndex { $0 === self }.map { $0 + 1 }
    }

    // MARK: - Spec and checkpoint

    /// `true` once the Goal and Done when are written: the phase's blueprint.
    public var hasSpec: Bool {
        !goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !doneWhen.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Done-when items not yet ticked (`- [x]` marks one met).
    public var openCriteria: [String] {
        ShipReadiness.lines(in: doneWhen, droppingAnswered: true)
    }

    /// Live tasks in this phase that aren't completed, in plan order.
    public var openTasks: [DevTask] {
        (tasks ?? [])
            .filter { !$0.isCompleted && !$0.isInTrash }
            .sorted { $0.sortIndex < $1.sortIndex }
    }

    /// The checkpoint: what still stands between this phase and done.
    public var checkpoint: Checkpoint {
        Checkpoint(hasSpec: hasSpec, openCriteria: openCriteria.count, openTasks: openTasks.count)
    }

    /// What's left before a phase can be finished. A fact: screens word it.
    public struct Checkpoint: Equatable, Sendable {
        public let hasSpec: Bool
        public let openCriteria: Int
        public let openTasks: Int

        public var isClear: Bool { hasSpec && openCriteria == 0 && openTasks == 0 }
    }

    // MARK: - Tasks

    /// Puts a plan task in this phase (moving it from any other phase), adding it to the plan
    /// first when needed.
    public func addTask(_ task: DevTask) {
        if let plan, task.buildPlan !== plan { plan.addTask(task) }
        guard task.phase !== self else { return }
        task.phase?.tasks?.removeAll { $0 === task }
        task.phase = self
        tasks.append(task)
        task.touch()
        touch()
    }

    /// Takes a task out of this phase; it stays in the plan.
    public func removeTask(_ task: DevTask) {
        guard task.phase === self else { return }
        tasks?.removeAll { $0 === task }
        task.phase = nil
        task.touch()
        touch()
    }
}
