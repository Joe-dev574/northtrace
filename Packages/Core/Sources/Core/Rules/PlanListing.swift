//
//  PlanListing.swift
//  Core
//
//  Which plans the plans list shows, and in which groups (Phase 8, file 92), taken out of
//  Helix 1's BuildPlansView.swift so it's tested. Changes from Helix:
//  - Trashed plans are never shown; Helix's list showed every plan in the store.
//  - The groups follow `BuildStatus.sortPriority` (Hardening, Building, Paused, Shaping, Idea,
//    Shipped), the one order every Dev list uses; Helix listed them by hand.
//  - The search is the other lists' (every word, any order, any case or accent, in the title,
//    every section and the learnings); Helix's plan search matched one phrase.
//  - Shipped plans are listed most recently shipped first; the others newest first. Ties fall
//    back to the id, so the order doesn't change between redraws.
//

import Foundation

public nonisolated enum PlanListing {

    /// Which project's plans to show.
    public enum ProjectScope: Hashable, Sendable {
        case all
        /// Plans in no project.
        case none
        case project(UUID)
    }

    /// What the list is narrowed to.
    public struct Filter: Equatable, Sendable {
        public var project: ProjectScope
        /// One stage only (set from Dev Home), or `nil` for every stage.
        public var stage: BuildStatus?
        public var query: String

        public init(project: ProjectScope = .all, stage: BuildStatus? = nil, query: String = "") {
            self.project = project
            self.stage = stage
            self.query = query
        }
    }

    /// One stage's plans.
    public struct Group: Equatable, Identifiable {
        public let status: BuildStatus
        public let plans: [BuildPlan]

        public var id: BuildStatus { status }
    }

    /// The plans `filter` lets through, grouped by stage in `sortPriority` order. Stages with
    /// no plans are left out.
    public static func groups(_ plans: [BuildPlan], filter: Filter) -> [Group] {
        let words = filter.query.split(whereSeparator: \.isWhitespace).map(String.init)
        let shown = plans.filter { plan in
            guard !plan.isInTrash else { return false }
            switch filter.project {
            case .all: break
            case .none: if plan.project != nil { return false }
            case .project(let id): if plan.project?.id != id { return false }
            }
            if let stage = filter.stage, plan.status != stage { return false }
            let text = ([plan.title, plan.learnings] + PlanSection.allCases.map(plan.text(of:))).joined(separator: "\n")
            return words.allSatisfy { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
        return BuildStatus.allCases
            .sorted { $0.sortPriority < $1.sortPriority }
            .compactMap { status in
                let plans = shown.filter { $0.status == status }.sorted { lhs, rhs in
                    let (left, right) = status == .shipped
                        ? (lhs.shippedAt ?? lhs.createdAt, rhs.shippedAt ?? rhs.createdAt)
                        : (lhs.createdAt, rhs.createdAt)
                    return left != right ? left > right : lhs.id.uuidString < rhs.id.uuidString
                }
                return plans.isEmpty ? nil : Group(status: status, plans: plans)
            }
    }
}
