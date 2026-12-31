//
//  BuildPlan+Stages.swift
//  Core
//
//  The stage changes, ported from Helix 1's BuildPlan.swift (Phase 2, file 23). Same moves and
//  gates as Helix (its BuildStatusTests come across), with `startBuilding` for Helix's
//  `activate` and dates passed in. One stage change = one named undo step: the caller
//  (`BuildPlan.performStageChange`, file 32) wraps these.
//
//  The hardening checklist (`HardeningCheck`, file 32) is the general one for now; checklists
//  by tech stack are a Phase 8 task. Checklist tasks are found by their key, never their title.
//

import Foundation

extension BuildPlan {

    /// Idea → Shaping: the idea is worth writing down properly.
    public func startShaping(at date: Date = .now) {
        guard status == .idea else { return }
        statusRawValue = BuildStatus.shaping.rawValue
        touch(at: date)
    }

    /// Idea, Shaping or Paused → Building. Refused (returns `false`) until the required
    /// sections are filled in, so an empty plan can't pass for work in progress. Idea → Building
    /// is allowed, as in Helix, when the plan is already written up.
    @discardableResult
    public func startBuilding(at date: Date = .now) -> Bool {
        guard [.idea, .shaping, .paused].contains(status), isMinimallyComplete else { return false }
        statusRawValue = BuildStatus.building.rawValue
        touch(at: date)
        return true
    }

    /// Building → Hardening. Adds the hardening checklist as tasks, each carrying its
    /// `HardeningCheck` key. A check the plan already has (even renamed, done or in the Trash)
    /// isn't added again, so moving back and forth never duplicates them. Refused (returns
    /// `false`) while a phase isn't done.
    @discardableResult
    public func harden(at date: Date = .now) -> Bool {
        guard status == .building, phasesComplete else { return false }
        let existing = Set((tasks ?? []).compactMap(\.hardeningCheck))
        for check in HardeningCheck.allCases where !existing.contains(check) {
            let task = DevTask(title: check.displayName)
            task.hardeningCheckRawValue = check.rawValue
            modelContext?.insert(task)
            addTask(task)
        }
        statusRawValue = BuildStatus.hardening.rawValue
        touch(at: date)
        return true
    }

    /// Progress through the hardening checklist (live checklist tasks only), or `nil` when the
    /// plan hasn't been through Hardening.
    public var hardeningProgress: (done: Int, total: Int)? {
        let checks = (tasks ?? []).filter { $0.hardeningCheck != nil && !$0.isInTrash }
        guard !checks.isEmpty else { return nil }
        return (checks.filter(\.isCompleted).count, checks.count)
    }

    /// Building or Hardening → Paused. Resuming (`startBuilding`) returns it to Building.
    public func pause(at date: Date = .now) {
        guard status.isInProgress else { return }
        statusRawValue = BuildStatus.paused.rawValue
        touch(at: date)
    }

    /// Building or Hardening → Shipped, stamping `shippedAt`. Refused until the required
    /// sections are filled in and every phase is done.
    @discardableResult
    public func ship(at date: Date = .now) -> Bool {
        guard status.isInProgress, isMinimallyComplete, phasesComplete else { return false }
        statusRawValue = BuildStatus.shipped.rawValue
        shippedAt = date
        touch(at: date)
        return true
    }

    /// Shipped → Building, for work found after shipping.
    public func reopen(at date: Date = .now) {
        guard status == .shipped else { return }
        statusRawValue = BuildStatus.building.rawValue
        shippedAt = nil
        touch(at: date)
    }
}
