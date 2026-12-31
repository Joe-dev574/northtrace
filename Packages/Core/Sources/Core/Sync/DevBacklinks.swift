//
//  DevBacklinks.swift
//  Core
//
//  The Dev items that link to a note (Phase 8, deferred from file 66's backlinks): plans,
//  issues and decisions whose Markdown holds the note's link by id (`northtrace://note/<id>`),
//  written with `[[` in their sections. Helix scanned Dev bodies for `[[title]]`, so renaming a
//  note lost these backlinks; links by id survive renames. The note inspector lists these with
//  the notes that link to the note (`Note.backlinks(in:)`).
//

import Foundation

public nonisolated enum DevBacklinks {

    /// One Dev item that links to the note.
    public struct Item: Identifiable {
        public let target: NavigationTarget
        public let title: String
        public let systemImage: String
        public let updatedAt: Date

        public var id: NavigationTarget { target }
    }

    /// Live plans, issues and decisions whose text links to the note with `noteID`, most
    /// recently edited first. A plan's sections, learnings and phase specs count; an issue's
    /// notes and resolution; a decision's rationale and alternatives.
    public static func items(linkingTo noteID: UUID, plans: [BuildPlan], issues: [IssueLog],
                             decisions: [Decision]) -> [Item] {
        guard let link = SyncResolver.link(toNote: noteID)?.absoluteString else { return [] }
        func links(_ texts: [String]) -> Bool { texts.contains { $0.contains(link) } }

        var found: [Item] = []
        for plan in plans where !plan.isInTrash {
            let phaseTexts = plan.sortedPhases.flatMap { [$0.goal, $0.doneWhen] }
            if links(PlanSection.allCases.map(plan.text(of:)) + [plan.learnings] + phaseTexts) {
                found.append(Item(target: .plan(plan.id), title: plan.title, systemImage: "doc.text.below.ecg",
                                  updatedAt: plan.updatedAt))
            }
        }
        for issue in issues where !issue.isInTrash && links([issue.notes, issue.resolution]) {
            found.append(Item(target: .issue(issue.id), title: issue.title, systemImage: "ant.circle",
                              updatedAt: issue.updatedAt))
        }
        for decision in decisions where !decision.isInTrash && links([decision.rationale, decision.alternatives]) {
            found.append(Item(target: .decision(decision.id), title: decision.title, systemImage: "bookmark.circle",
                              updatedAt: decision.updatedAt))
        }
        return found.sorted { lhs, rhs in
            lhs.updatedAt != rhs.updatedAt ? lhs.updatedAt > rhs.updatedAt : lhs.title < rhs.title
        }
    }
}
