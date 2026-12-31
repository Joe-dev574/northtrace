//
//  BuildPlan.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 23), split into four files: this one (fields and
//  links), BuildPlan+Stages, BuildPlan+Progress and PlanSection. Changes from Helix:
//  - Section fields named as on screen (`what`, `why`, `doneWhen`); `risks` and `learnings`
//    are plain strings like the other sections (Helix made two of them optional).
//  - The stage is stored as its raw string (`statusRawValue`) so queries can filter by it.
//  - Container rule (decision 9CE7EC8C): a plan goes to the Trash with its live tasks under one
//    timestamp, and its links unlink (Helix cascaded its tasks while its header comment said
//    "all relationships use nullify").
//  - Setting a parent refuses loops. Helix guarded loops only in its parent picker, so a sync
//    conflict (A under B on one Mac, B under A on another) made `rolledUpProgress` recurse
//    forever.
//  - Every link is set through a domain function that sets both sides.
//  - `decisions` arrived with Decision (file 25), `issues` with IssueLog (file 26) and `release`
//    with Release (file 27); `phases` are new (decision F46BF1A1, BuildPlan+Phases).
//

import Foundation
import SwiftData

/// A Build Plan: the living document for a feature, version or area of work. The sections
/// (what, why, open questions, done when) are the product; tasks, decisions and issues hang
/// off it. A shipped plan becomes a permanent record.
@Model
public nonisolated final class BuildPlan: SyncedRecord {
    public var id: UUID = UUID()
    /// Feature or version name, for example "v1.2 Dev Module".
    public var title: String = ""

    // MARK: Sections

    /// Tech stack, file paths, frameworks and patterns to follow.
    public var context: String = ""
    /// What will exist that doesn't today, in plain words. Required.
    public var what: String = ""
    /// The problem it solves. Required.
    public var why: String = ""
    /// Unknowns, kept visible. `- [x]` marks a question answered.
    public var openQuestions: String = ""
    /// What "shipped" means for this plan. Required.
    public var doneWhen: String = ""
    public var risks: String = ""
    /// What was learned: written mostly once a plan is paused or shipped.
    public var learnings: String = ""

    // MARK: Stage and dates

    /// The stored `BuildStatus`. Use `status`; changes go through the stage functions.
    public internal(set) var statusRawValue: String = BuildStatus.defaultStatus.rawValue
    /// Set when the plan ships; the date of the permanent record.
    public internal(set) var shippedAt: Date?
    public var targetShipDate: Date?
    /// The stored `BuildPlanTemplate` the plan was started from. Use `template` / `apply(_:)`.
    public internal(set) var templateRawValue: String = BuildPlanTemplate.blank.rawValue

    // MARK: External references

    public var commitHash: String?
    public var prURL: String?
    public var externalTicketURL: String?

    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now
    public var deletedAt: Date?

    // MARK: Relationships (all unlink; see the container rule above)

    @Relationship(deleteRule: .nullify, inverse: \DevTask.buildPlan)
    public internal(set) var tasks: [DevTask]? = []
    @Relationship(deleteRule: .nullify, inverse: \Note.linkedPlans)
    public private(set) var relatedNotes: [Note]? = []
    /// The larger plan this is a phase of, if any.
    public internal(set) var parent: BuildPlan?
    @Relationship(deleteRule: .nullify, inverse: \BuildPlan.parent)
    public internal(set) var children: [BuildPlan]? = []
    /// The plan's own Constitution; `nil` means the Default applies.
    @Relationship(deleteRule: .nullify, inverse: \Constitution.plans)
    public private(set) var constitution: Constitution?
    @Relationship(deleteRule: .nullify, inverse: \Project.buildPlans)
    public private(set) var project: Project?
    /// Decisions made in this plan. Set through `Decision.link(to:)`.
    public internal(set) var decisions: [Decision]? = []
    /// Issues found during this plan. Set through `IssueLog.link(to:)`.
    public internal(set) var issues: [IssueLog]? = []
    /// The App Store version this plan shipped in. Set through `Release.include(_:)`.
    public internal(set) var release: Release?
    /// The plan's phases, its blueprint (decision F46BF1A1). Parts of the plan: purged with it.
    /// Set through `addPhase(_:)`; read `sortedPhases`.
    @Relationship(deleteRule: .cascade, inverse: \PlanPhase.plan)
    public internal(set) var phases: [PlanPhase]? = []

    public init(title: String, status: BuildStatus = .defaultStatus) {
        self.title = title
        self.statusRawValue = status.rawValue
    }

    public var status: BuildStatus {
        BuildStatus(rawValue: statusRawValue) ?? .defaultStatus
    }

    // MARK: - Links (both sides, one place)

    /// Adds a task to the plan, after the existing ones (moving it from any other plan).
    public func addTask(_ task: DevTask) {
        guard !(tasks ?? []).contains(where: { $0 === task }) else { return }
        task.buildPlan?.tasks?.removeAll { $0 === task }
        task.sortIndex = ((tasks ?? []).map(\.sortIndex).max() ?? -1) + 1
        tasks.append(task)
        task.buildPlan = self
        touch()
    }

    public func link(_ note: Note) {
        guard !(relatedNotes ?? []).contains(where: { $0 === note }) else { return }
        relatedNotes.append(note)
        if !(note.linkedPlans ?? []).contains(where: { $0 === self }) {
            note.linkedPlans.append(self)
        }
        touch()
    }

    public func unlink(_ note: Note) {
        relatedNotes?.removeAll { $0 === note }
        note.linkedPlans?.removeAll { $0 === self }
        touch()
    }

    /// Makes this a phase of `newParent` (or a top-level plan with `nil`). Returns `false`,
    /// changing nothing, if that would put the plan inside itself.
    @discardableResult
    public func setParent(_ newParent: BuildPlan?) -> Bool {
        if let newParent, newParent === self || newParent.isDescendant(of: self) {
            return false
        }
        parent?.children?.removeAll { $0 === self }
        parent = newParent
        if let newParent, !(newParent.children ?? []).contains(where: { $0 === self }) {
            newParent.children.append(self)
        }
        touch()
        return true
    }

    /// `true` if `ancestor` is somewhere above this plan. Stops if sync has made a loop.
    public func isDescendant(of ancestor: BuildPlan) -> Bool {
        var seen: Set<ObjectIdentifier> = []
        var current = parent
        while let plan = current, seen.insert(ObjectIdentifier(plan)).inserted {
            if plan === ancestor { return true }
            current = plan.parent
        }
        return false
    }

    /// Picks the plan's own Constitution, or `nil` to follow the Default.
    public func follow(_ newConstitution: Constitution?) {
        constitution?.plans?.removeAll { $0 === self }
        constitution = newConstitution
        if let newConstitution, !(newConstitution.plans ?? []).contains(where: { $0 === self }) {
            newConstitution.plans.append(self)
        }
        touch()
    }

    public func assign(to newProject: Project?) {
        project?.buildPlans?.removeAll { $0 === self }
        project = newProject
        if let newProject, !(newProject.buildPlans ?? []).contains(where: { $0 === self }) {
            newProject.buildPlans.append(self)
        }
        touch()
    }

    // MARK: - Trash (the plan and its live tasks)

    public func moveToTrashWithContents(at date: Date = .now) {
        for task in tasks ?? [] where !task.isInTrash { task.moveToTrash(at: date) }
        moveToTrash(at: date)
    }

    /// Restores the plan and only the tasks that went to the Trash with it.
    public func restoreFromTrash(at date: Date = .now) {
        guard let trashedAt = deletedAt else { return }
        for task in tasks ?? [] where task.deletedAt == trashedAt { task.restore(at: date) }
        restore(at: date)
    }
}
