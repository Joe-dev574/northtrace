//
//  SearchRanking+Everything.swift
//  Core
//
//  Search for the kinds the Mac finds through its own lists and the palette (Phase 10c, new
//  in NorthTrace): projects, build plans, issues, decisions, releases and Constitutions, for
//  the iPhone and iPad's one search of everything. Each kind matches the way tasks and notes
//  do (`TextSearch`: every word, in any order, ignoring case and accents), over a few more
//  fields than its own `matches(query:)` (the project or plan it belongs to), and is ranked
//  the same way (title matches first, then the newest change, then id).
//

import Foundation

public nonisolated extension SearchRanking {

    /// The projects matching `query` by title, subtitle or phase, best first.
    static func projects(_ projects: [Project], query: String) -> [Project] {
        found(projects, query: query, title: \.title) { [$0.title, $0.subtitle ?? "", $0.phase ?? ""] }
    }

    /// The build plans matching `query` by title, any section or the learnings, best first.
    static func plans(_ plans: [BuildPlan], query: String) -> [BuildPlan] {
        found(plans, query: query, title: \.title) { plan in
            [plan.title, plan.learnings, plan.project?.title ?? ""] + PlanSection.allCases.map(plan.text(of:))
        }
    }

    /// The issues matching `query` by title, notes, resolution or project, best first.
    static func issues(_ issues: [IssueLog], query: String) -> [IssueLog] {
        found(issues, query: query, title: \.title) { issue in
            [issue.title, issue.notes, issue.resolution, issue.project?.title ?? "", issue.plan?.title ?? ""]
        }
    }

    /// The decisions matching `query` by title, rationale, alternatives or plan, best first.
    static func decisions(_ decisions: [Decision], query: String) -> [Decision] {
        found(decisions, query: query, title: \.title) { decision in
            [decision.title, decision.rationale, decision.alternatives, decision.plan?.title ?? ""]
        }
    }

    /// The releases matching `query` by version, build, kind, notes, project or App Review
    /// notes (so a phrase from Apple's message finds the release), best first.
    static func releases(_ releases: [Release], query: String) -> [Release] {
        found(releases, query: query, title: \.version) { release in
            [release.version, release.buildNumber, release.kind.displayName, release.whatsNew,
             release.internalNotes, release.project?.title ?? ""]
                + release.sortedSubmissions.flatMap { [$0.guidelines, $0.appleMessage, $0.resolution] }
        }
    }

    /// The Constitutions matching `query` by name or any of their sections, best first.
    static func constitutions(_ constitutions: [Constitution], query: String) -> [Constitution] {
        found(constitutions, query: query, title: \.name) { constitution in
            [constitution.name, constitution.techStack, constitution.conventions,
             constitution.preferredPatterns, constitution.constraints]
        }
    }

    /// The live items whose `fields` hold every word of `query`, ranked. A blank query finds nothing.
    private static func found<Item: SyncedRecord>(_ items: [Item], query: String, title: KeyPath<Item, String>,
                                                  fields: (Item) -> [String]) -> [Item] {
        let words = words(in: query)
        guard !words.isEmpty else { return [] }
        let matching = items.filter { !$0.isInTrash && TextSearch.matches(query, in: fields($0)) }
        return ranked(matching, words: words, title: title)
    }
}
