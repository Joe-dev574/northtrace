//
//  IssueLog.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 26), with the "severity, then newest" sort from
//  IssueSeverity+Ordering. The name stays `IssueLog`: `Issue` would clash with Swift Testing's
//  `Issue`, as `Attachment` did. Changes from Helix:
//  - Status changes go through the model (`setStatus`, `resolve(with:)`), which owns
//    `resolvedAt`. Helix set status and date by hand in the detail screen, the issue list and the
//    connector, and the connector re-dated an issue that was already resolved.
//  - Status and severity are stored as raw values so queries can filter by them.
//  - The model returns facts, not sentences: `daysOpen(now:calendar:)` (shared with DevTask
//    through DebtSurfaceable) instead of Helix's English `ageDescription` ("1 week", "2 months").
//  - The shared SyncedRecord fields (Helix had no updatedAt and undid deletes by rebuilding the
//    issue from a hand-copied snapshot); `resolution` is a plain string like the plan sections.
//  - Every link is set through a domain function that sets both sides; `release` arrived with
//    Release (file 27).
//

import Foundation
import SwiftData

/// An entry in the issue log: not a ticket system, a scratchpad with memory. The `notes` are
/// the heart of it: what was seen, what was tried, hypotheses. Once resolved, it's searchable
/// history.
@Model
public nonisolated final class IssueLog: SyncedRecord {
    public var id: UUID = UUID()
    /// A short description ("Crash on cold launch while sync is pending").
    public var title: String = ""
    /// Freeform notes; Markdown-friendly, no length limit.
    public var notes: String = ""
    /// What actually fixed it.
    public var resolution: String = ""
    /// Shows the issue in the Tech Debt view.
    public var isTechDebt: Bool = false

    /// The stored `IssueStatus`. Use `status` / `setStatus(_:)` / `resolve(with:)`.
    public private(set) var statusRawValue: String = IssueStatus.defaultStatus.rawValue
    /// The stored `IssueSeverity`. Use `severity`.
    public private(set) var severityRawValue: Int = IssueSeverity.defaultSeverity.rawValue
    /// When the issue was last resolved; `nil` while it's open.
    public private(set) var resolvedAt: Date?

    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now
    public var deletedAt: Date?

    // MARK: Relationships (all unlink: an issue is a record and outlives what it's linked to)

    /// The plan it was found during.
    @Relationship(deleteRule: .nullify, inverse: \BuildPlan.issues)
    public private(set) var plan: BuildPlan?
    /// The decision that resolves it.
    @Relationship(deleteRule: .nullify, inverse: \Decision.resolvedIssues)
    public private(set) var decision: Decision?
    /// The project it was logged against directly. See `belongs(to:)` for the full scope.
    @Relationship(deleteRule: .nullify, inverse: \Project.issues)
    public private(set) var project: Project?
    /// The release it was found in (beta feedback or an App Review rejection).
    public internal(set) var release: Release?

    public init(
        title: String,
        notes: String = "",
        severity: IssueSeverity = .defaultSeverity,
        isTechDebt: Bool = false,
        createdAt: Date = .now
    ) {
        self.title = title
        self.notes = notes
        self.severityRawValue = severity.rawValue
        self.isTechDebt = isTechDebt
        self.createdAt = createdAt
        self.updatedAt = createdAt
    }

    public var status: IssueStatus {
        IssueStatus(rawValue: statusRawValue) ?? .defaultStatus
    }

    public var severity: IssueSeverity {
        get { IssueSeverity(rawValue: severityRawValue) ?? .defaultSeverity }
        set {
            guard newValue != severity else { return }
            severityRawValue = newValue.rawValue
            touch()
        }
    }

    // MARK: - Status changes (the one place that sets `resolvedAt`)

    /// Moves the issue to `newStatus`. Resolving stamps `resolvedAt` (once: resolving an
    /// already-resolved issue keeps its date); any other status clears it. The resolution text
    /// is kept on reopening, as a record of what was tried.
    public func setStatus(_ newStatus: IssueStatus, at date: Date = .now) {
        guard newStatus != status else { return }
        statusRawValue = newStatus.rawValue
        resolvedAt = newStatus == .resolved ? date : nil
        touch(at: date)
    }

    /// Resolves the issue, recording what fixed it. `nil` keeps the current resolution text.
    public func resolve(with summary: String? = nil, at date: Date = .now) {
        if let summary, summary != resolution {
            resolution = summary
            touch(at: date)
        }
        setStatus(.resolved, at: date)
    }

    // MARK: - Links (both sides, one place)

    public func link(to newPlan: BuildPlan?) {
        plan?.issues?.removeAll { $0 === self }
        plan = newPlan
        if let newPlan, !(newPlan.issues ?? []).contains(where: { $0 === self }) {
            newPlan.issues.append(self)
        }
        touch()
    }

    /// Links the decision that resolves this issue (or `nil` to unlink). Doesn't change the status.
    public func link(decision newDecision: Decision?) {
        decision?.resolvedIssues?.removeAll { $0 === self }
        decision = newDecision
        if let newDecision, !(newDecision.resolvedIssues ?? []).contains(where: { $0 === self }) {
            newDecision.resolvedIssues.append(self)
        }
        touch()
    }

    public func assign(to newProject: Project?) {
        project?.issues?.removeAll { $0 === self }
        project = newProject
        if let newProject, !(newProject.issues ?? []).contains(where: { $0 === self }) {
            newProject.issues.append(self)
        }
        touch()
    }

    /// Links the release it was found in (or `nil` to unlink).
    public func link(release newRelease: Release?) {
        release?.issues?.removeAll { $0 === self }
        release = newRelease
        if let newRelease, !(newRelease.issues ?? []).contains(where: { $0 === self }) {
            newRelease.issues.append(self)
        }
        touch()
    }

    /// `true` when the issue is logged in `project` directly or linked to one of its plans.
    public func belongs(to project: Project) -> Bool {
        self.project?.id == project.id || plan?.project?.id == project.id
    }

    // MARK: - Search and sorting
    // (`daysOpen(now:calendar:)` comes with DebtSurfaceable, in TechDebt.swift.)

    /// Every word of `query` in the title, notes or resolution (`TextSearch`).
    public func matches(query: String) -> Bool {
        TextSearch.matches(query, in: [title, notes, resolution])
    }

    /// List order: most severe first, then newest first within a severity.
    public static func severityThenNewest(_ lhs: IssueLog, _ rhs: IssueLog) -> Bool {
        if lhs.severity != rhs.severity { return lhs.severity < rhs.severity }
        return lhs.createdAt > rhs.createdAt
    }
}
