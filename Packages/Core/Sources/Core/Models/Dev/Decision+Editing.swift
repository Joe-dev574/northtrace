//
//  Decision+Editing.swift
//  Core
//
//  Making and editing a decision from the Mac's decision screens (Phase 8, file 89), taken out
//  of Helix 1's DecisionLogView.swift (its New Decision sheet) and DecisionDetailView.swift.
//  Changes from Helix:
//  - One function per edit, each stamping the decision once; Helix bound the fields straight
//    to the model, so editing never moved the decision's edit date.
//  - A new decision is made in one place, optionally from a plan, and a blank title makes
//    nothing.
//

import Foundation
import SwiftData

extension Decision {

    /// A new decision (in effect) titled `title` (trimmed); `nil` for a blank title.
    @MainActor
    public static func makeNew(titled title: String, rationale: String = "", plan: BuildPlan? = nil,
                               context: ModelContext, at date: Date = .now) -> Decision? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let decision = Decision(title: trimmed, rationale: rationale.trimmingCharacters(in: .whitespacesAndNewlines),
                                decidedAt: date)
        context.insert(decision)
        if let plan { decision.link(to: plan) }
        return decision
    }

    public func rename(to newTitle: String, at date: Date = .now) {
        guard newTitle != title else { return }
        title = newTitle
        touch(at: date)
    }

    public func setRationale(_ text: String, at date: Date = .now) {
        guard text != rationale else { return }
        rationale = text
        touch(at: date)
    }

    public func setAlternatives(_ text: String, at date: Date = .now) {
        guard text != alternatives else { return }
        alternatives = text
        touch(at: date)
    }

    /// The live issues this decision resolves, newest first.
    public var liveResolvedIssues: [IssueLog] {
        (resolvedIssues ?? []).filter { !$0.isInTrash }.sorted { $0.createdAt > $1.createdAt }
    }

    /// Live decisions this one replaced.
    public var liveReplaced: [Decision] {
        (replaces ?? []).filter { !$0.isInTrash }.sorted { $0.decidedAt > $1.decidedAt }
    }
}

/// Which decisions the decision log shows, and in which groups (Phase 8, file 89).
public nonisolated enum DecisionListing {

    public struct Groups: Equatable {
        public var inEffect: [Decision] = []
        public var replaced: [Decision] = []
        public var withdrawn: [Decision] = []

        public var isEmpty: Bool { inEffect.isEmpty && replaced.isEmpty && withdrawn.isEmpty }
    }

    /// The live decisions matching every word of `query` (any case, any accents, in the title,
    /// rationale and alternatives), newest decided first, grouped by status. Replaced and
    /// withdrawn ones only when `showsRetired`. Ties fall back to the id.
    public static func groups(_ decisions: [Decision], showsRetired: Bool, query: String = "") -> Groups {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let shown = decisions.filter { decision in
            guard !decision.isInTrash, showsRetired || !decision.isRetired else { return false }
            let text = [decision.title, decision.rationale, decision.alternatives].joined(separator: "\n")
            return words.allSatisfy { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }.sorted { lhs, rhs in
            lhs.decidedAt != rhs.decidedAt ? lhs.decidedAt > rhs.decidedAt : lhs.id.uuidString < rhs.id.uuidString
        }
        return Groups(inEffect: shown.filter { $0.status == .inEffect },
                      replaced: shown.filter { $0.status == .replaced },
                      withdrawn: shown.filter { $0.status == .withdrawn })
    }
}
