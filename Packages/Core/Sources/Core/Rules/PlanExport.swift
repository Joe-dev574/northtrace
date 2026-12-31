//
//  PlanExport.swift
//  Core
//
//  A Build Plan as Markdown (Phase 8, file 91): Copy as Markdown, and the Spec-Kit style
//  package of files (plan.md, tasks.md, decisions.md, issues.md, learnings.md) that coding
//  agents read. Taken out of Helix 1's BuildPlanDetailView.swift. Changes from Helix:
//  - Pure and tested; the screen only copies or writes what this returns. The Phase 9
//    connector can use the same text.
//  - Phases are included (decision F46BF1A1), with their goal, Done when and status.
//  - Trashed tasks, decisions and issues are left out; Helix exported them.
//  - Dates are written yyyy-MM-dd, the same in every language, and the headings are fixed
//    English like the file names, because the files are read by tools, not shown in the app.
//  - The folder name keeps letters from every language (Helix's slug did too) but never
//    starts or ends with a dash.
//

import Foundation

public nonisolated enum PlanExport {

    /// One file of the package.
    public struct File: Equatable, Sendable {
        public let name: String
        public let text: String
    }

    /// Everything in one Markdown document, the parts separated by rules.
    @MainActor
    public static func markdown(of plan: BuildPlan) -> String {
        files(of: plan).map(\.text).joined(separator: "\n\n---\n\n")
    }

    /// The package's files; parts with nothing in them are left out. `plan.md` is always there.
    @MainActor
    public static func files(of plan: BuildPlan) -> [File] {
        [
            File(name: "plan.md", text: planText(plan)),
            tasksText(plan).map { File(name: "tasks.md", text: $0) },
            decisionsText(plan).map { File(name: "decisions.md", text: $0) },
            issuesText(plan).map { File(name: "issues.md", text: $0) },
            learningsText(plan).map { File(name: "learnings.md", text: $0) },
        ].compactMap { $0 }
    }

    /// A folder name made from the plan's title: lower case, words joined by dashes. A title
    /// with no letters or digits gives "plan-" and the start of the plan's id.
    @MainActor
    public static func folderName(for plan: BuildPlan) -> String {
        let words = plan.title.lowercased()
            .split { !$0.isLetter && !$0.isNumber }
        return words.isEmpty ? "plan-\(plan.id.uuidString.prefix(8).lowercased())" : words.joined(separator: "-")
    }

    // MARK: - Parts

    @MainActor
    static func planText(_ plan: BuildPlan) -> String {
        var lines = ["# \(plan.title.isEmpty ? "Untitled Plan" : plan.title)", ""]
        lines.append("- **Stage:** \(plan.status.rawValue)")
        lines.append("- **Created:** \(day(plan.createdAt))")
        if let shipped = plan.shippedAt { lines.append("- **Shipped:** \(day(shipped))") }
        if let target = plan.targetShipDate, plan.status != .shipped { lines.append("- **Target ship:** \(day(target))") }
        if let pr = plan.prURL { lines.append("- **PR:** \(pr)") }
        if let commit = plan.commitHash { lines.append("- **Commit:** `\(commit)`") }
        if let ticket = plan.externalTicketURL { lines.append("- **Ticket:** \(ticket)") }

        let headings: [(PlanSection, String)] = [
            (.context, "Context"), (.what, "What"), (.why, "Why"),
            (.openQuestions, "Open Questions"), (.doneWhen, "Done When"), (.risks, "Risks"),
        ]
        for (section, heading) in headings {
            let body = plan.text(for: section).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !body.isEmpty else { continue }
            lines += ["", "## \(heading)", "", body]
        }

        let phases = plan.sortedPhases
        if !phases.isEmpty {
            lines += ["", "## Phases"]
            for (index, phase) in phases.enumerated() {
                lines += ["", "### Phase \(index + 1): \(phase.title) (\(phase.status.rawValue))"]
                let goal = phase.goal.trimmingCharacters(in: .whitespacesAndNewlines)
                let done = phase.doneWhen.trimmingCharacters(in: .whitespacesAndNewlines)
                if !goal.isEmpty { lines += ["", "**Goal:** \(goal)"] }
                if !done.isEmpty { lines += ["", "**Done when:**", "", done] }
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    @MainActor
    static func tasksText(_ plan: BuildPlan) -> String? {
        let tasks = (plan.tasks ?? []).filter { !$0.isInTrash }.sorted { $0.sortIndex < $1.sortIndex }
        guard !tasks.isEmpty else { return nil }
        var lines = ["# Tasks", ""]
        for task in tasks {
            let phase = task.phase.flatMap { $0.isInTrash ? nil : $0.number }.map { " (Phase \($0))" } ?? ""
            lines.append("- [\(task.isCompleted ? "x" : " ")] \(task.title)\(phase)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    @MainActor
    static func decisionsText(_ plan: BuildPlan) -> String? {
        let decisions = (plan.decisions ?? []).filter { !$0.isInTrash }.sorted { $0.decidedAt < $1.decidedAt }
        guard !decisions.isEmpty else { return nil }
        var lines = ["# Decisions"]
        for decision in decisions {
            lines += ["", "## \(decision.title.isEmpty ? "Untitled" : decision.title)",
                      "- **Status:** \(decision.status.rawValue) · \(day(decision.decidedAt))"]
            let why = decision.rationale.trimmingCharacters(in: .whitespacesAndNewlines)
            let alternatives = decision.alternatives.trimmingCharacters(in: .whitespacesAndNewlines)
            if !why.isEmpty { lines += ["", why] }
            if !alternatives.isEmpty { lines += ["", "**Alternatives considered:**", "", alternatives] }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    @MainActor
    static func issuesText(_ plan: BuildPlan) -> String? {
        let issues = (plan.issues ?? []).filter { !$0.isInTrash }.sorted { $0.createdAt < $1.createdAt }
        guard !issues.isEmpty else { return nil }
        var lines = ["# Issues"]
        for issue in issues {
            lines += ["", "## \(issue.title.isEmpty ? "Untitled" : issue.title)\(issue.isTechDebt ? " (tech debt)" : "")",
                      "- **Status:** \(issue.status.rawValue) · **Severity:** \(issue.severity.rawValue)"]
            let notes = issue.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolution = issue.resolution.trimmingCharacters(in: .whitespacesAndNewlines)
            if !notes.isEmpty { lines += ["", notes] }
            if !resolution.isEmpty { lines += ["", "**Resolution:**", "", resolution] }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    @MainActor
    static func learningsText(_ plan: BuildPlan) -> String? {
        let learnings = plan.learnings.trimmingCharacters(in: .whitespacesAndNewlines)
        return learnings.isEmpty ? nil : "# Learnings\n\n\(learnings)\n"
    }

    /// yyyy-MM-dd in the current time zone, the same in every language.
    private static func day(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day().dateSeparator(.dash))
    }
}
