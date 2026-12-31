//
//  Decision.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 25). Changes from Helix:
//  - "Replaced" links to the decision that replaced it (`replacedBy` / `replaces`), set
//    together with the status by `replace(with:)`. Helix had only the status, so which decision
//    took over was written in prose ("it replaces … BC5FBA70"): data hidden in text.
//  - The shared SyncedRecord fields (Helix's Decision had no updatedAt); the status is stored as
//    its raw string so queries can filter by it; `alternatives` is a plain string.
//  - The date formatting moved to the screens.
//  - `resolvedIssues` arrived with IssueLog (file 26).
//

import Foundation
import SwiftData

/// An entry in the decision log: what was decided, why, and what else was considered.
/// Changing its status never deletes or hides it.
@Model
public nonisolated final class Decision: SyncedRecord {
    public var id: UUID = UUID()
    /// The decision itself, in one line ("Use SwiftData, not Core Data").
    public var title: String = ""
    /// Why this path was chosen.
    public var rationale: String = ""
    /// What else was considered, and why not.
    public var alternatives: String = ""
    /// The stored `DecisionStatus`. Use `status` / `replace(with:)` / `withdraw()`.
    public internal(set) var statusRawValue: String = DecisionStatus.defaultStatus.rawValue
    /// When it was decided; the main sort key.
    public var decidedAt: Date = Date.now
    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now
    public var deletedAt: Date?

    /// The plan this decision came from, if any.
    @Relationship(deleteRule: .nullify, inverse: \BuildPlan.decisions)
    public private(set) var plan: BuildPlan?
    /// The newer decision that took this one's place (status `replaced`).
    public private(set) var replacedBy: Decision?
    /// Older decisions this one replaced.
    @Relationship(deleteRule: .nullify, inverse: \Decision.replacedBy)
    public private(set) var replaces: [Decision]? = []
    /// Issues this decision resolves. Set through `IssueLog.link(decision:)`.
    public internal(set) var resolvedIssues: [IssueLog]? = []

    public init(title: String, rationale: String = "", decidedAt: Date = .now) {
        self.title = title
        self.rationale = rationale
        self.decidedAt = decidedAt
    }

    public var status: DecisionStatus {
        DecisionStatus(rawValue: statusRawValue) ?? .defaultStatus
    }

    /// Replaced or withdrawn: kept as history, no longer followed.
    public var isRetired: Bool { status != .inEffect }

    // MARK: - Status changes

    /// Marks this decision replaced by `newer`, linking both ways.
    public func replace(with newer: Decision, at date: Date = .now) {
        guard newer !== self else { return }
        replacedBy?.replaces?.removeAll { $0 === self }
        replacedBy = newer
        if !(newer.replaces ?? []).contains(where: { $0 === self }) {
            newer.replaces.append(self)
        }
        statusRawValue = DecisionStatus.replaced.rawValue
        touch(at: date)
        newer.touch(at: date)
    }

    /// Withdraws the decision: dropped, with nothing in its place.
    public func withdraw(at date: Date = .now) {
        clearReplacement()
        statusRawValue = DecisionStatus.withdrawn.rawValue
        touch(at: date)
    }

    /// Puts the decision back in effect (undoing a replace or withdraw).
    public func reinstate(at date: Date = .now) {
        clearReplacement()
        statusRawValue = DecisionStatus.inEffect.rawValue
        touch(at: date)
    }

    private func clearReplacement() {
        replacedBy?.replaces?.removeAll { $0 === self }
        replacedBy = nil
    }

    // MARK: - Plan

    public func link(to newPlan: BuildPlan?) {
        plan?.decisions?.removeAll { $0 === self }
        plan = newPlan
        if let newPlan, !(newPlan.decisions ?? []).contains(where: { $0 === self }) {
            newPlan.decisions.append(self)
        }
        touch()
    }

    /// Every word of `query` in the title, rationale or alternatives (`TextSearch`).
    public func matches(query: String) -> Bool {
        TextSearch.matches(query, in: [title, rationale, alternatives])
    }
}
