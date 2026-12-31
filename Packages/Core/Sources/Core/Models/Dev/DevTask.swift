//
//  DevTask.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 22). Changes from Helix:
//  - The promoted task is a real relationship (`promotedTask`). Helix stored its UUID
//    ("a relationship would tangle the two schemas") and needed `resolvePromotedTask` and
//    `clearOrphanedPromotion` to tidy up after a deleted task; both models are in Core here,
//    and purging the task simply clears the link.
//  - The shared SyncedRecord fields, including `updatedAt` (Helix's DevTask had none).
//  - Mirroring onto the promoted task goes through `UserTask.complete(at:)` / `reopen()`
//    instead of setting its fields directly. Pushing the change to Apple Reminders belongs to
//    the Reminders service (Phase 6, Mac only).
//  - `notes` → `details`. Stale comments dropped.
//  - `buildPlan` arrived with BuildPlan (file 23); set through `BuildPlan.addTask(_:)`.
//    Tech-debt listing arrived with DebtSurfaceable (file 29, TechDebt.swift).
//  - Hardening checklist tasks carry a stable `hardeningCheck` key (file 32); Helix matched them
//    by title.
//

import Foundation
import SwiftData

/// A unit of work inside a Build Plan. Leaner than a `UserTask` (no priority, flag or due date);
/// it can be promoted to a full task when it needs those or a Reminder.
@Model
public nonisolated final class DevTask: SyncedRecord {
    public var id: UUID = UUID()
    public var title: String = ""
    public var details: String?
    public private(set) var isCompleted: Bool = false
    public private(set) var completedAt: Date?
    /// Listed with issues under Tech Debt.
    public var isTechDebt: Bool = false
    /// Position in the plan's task list.
    public var sortIndex: Int = 0
    /// The stored `HardeningCheck` when this task is a hardening checklist item. Use
    /// `hardeningCheck`; set by `BuildPlan.harden()`.
    public internal(set) var hardeningCheckRawValue: String?
    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now
    public var deletedAt: Date?

    /// The full task this was promoted to, if any. Purging that task clears the link.
    @Relationship(deleteRule: .nullify, inverse: \UserTask.promotedFrom)
    public private(set) var promotedTask: UserTask?
    /// The plan this task belongs to.
    public internal(set) var buildPlan: BuildPlan?
    /// The plan phase this task builds, if any. Set through `PlanPhase.addTask(_:)`.
    public internal(set) var phase: PlanPhase?

    public init(title: String, isTechDebt: Bool = false) {
        self.title = title
        self.isTechDebt = isTechDebt
    }

    /// The hardening checklist item this task stands for, if any.
    public var hardeningCheck: HardeningCheck? {
        hardeningCheckRawValue.flatMap(HardeningCheck.init(rawValue:))
    }

    // MARK: - Completion

    public func complete(at date: Date = .now) {
        guard !isCompleted else { return }
        isCompleted = true
        completedAt = date
        touch(at: date)
    }

    public func reopen(at date: Date = .now) {
        guard isCompleted else { return }
        isCompleted = false
        completedAt = nil
        touch(at: date)
    }

    // MARK: - Promotion

    /// Links this to the full task it was promoted to (both sides), and copies its title and
    /// completion across.
    public func promote(to task: UserTask) {
        promotedTask = task
        task.promotedFrom = self
        mirrorOntoPromotedTask()
        touch()
    }

    /// The promoted task, unless it's in the Trash.
    public var livePromotedTask: UserTask? {
        guard let promotedTask, !promotedTask.isInTrash else { return nil }
        return promotedTask
    }

    /// Copies the title and completion onto the promoted task, through the task's own methods.
    /// Returns `true` when something changed, so the caller knows to push it to Reminders.
    /// One way only: completing the Reminder doesn't tick this box (Phase 6 decides that).
    @discardableResult
    public func mirrorOntoPromotedTask(at date: Date = .now) -> Bool {
        guard let task = livePromotedTask else { return false }
        var changed = false
        if task.title != title {
            task.title = title
            task.touch(at: date)
            changed = true
        }
        if task.isCompleted != isCompleted {
            if isCompleted { task.complete(at: completedAt ?? date) } else { task.reopen(at: date) }
            changed = true
        }
        return changed
    }
}
