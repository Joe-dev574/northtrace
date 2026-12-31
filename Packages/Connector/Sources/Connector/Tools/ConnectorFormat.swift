//
//  ConnectorFormat.swift
//  Connector
//
//  How the read tools write their answers: compact Markdown with every item's id, so Claude
//  can follow up with a get_… call. Taken out of Helix 1's Services/HelixConnectorTools.swift
//  (Phase 9, file 102). Changes from Helix:
//  - The answers are for Claude, so they're fixed English like a log, with dates as yyyy-MM-dd;
//    names people see (stages, statuses, severities) come from Core's display names, followed
//    by the stored value where a filter takes it.
//  - The plan's next step is worded here from Core's facts (`PlanNextAction.Label`); Helix's
//    model built English titles.
//  - Trashed items are said to be in the Trash; the list tools leave them out (Helix didn't).
//

import Core
import Foundation
import SwiftData

@MainActor
enum ConnectorFormat {

    // MARK: - Lines

    static func note(_ note: Note) -> String {
        var line = "- \(title(note.title)) (id: \(note.id)) — \(note.type.displayName), updated \(day(note.updatedAt))"
        if let project = note.project, !project.isInTrash { line += ", project \(project.title)" }
        if let folder = note.folder, !folder.isInTrash { line += ", folder \(folder.name)" }
        return line
    }

    static func task(_ task: UserTask) -> String {
        var line = "- [\(task.isCompleted ? "x" : " ")] \(title(task.title)) (id: \(task.id))"
        var extras: [String] = []
        if let due = task.dueDate { extras.append("due \(day(due))") }
        if task.isFlagged { extras.append("flagged") }
        if let project = task.project, !project.isInTrash { extras.append("project \(project.title)") }
        if !extras.isEmpty { line += " — " + extras.joined(separator: ", ") }
        return line
    }

    static func project(_ project: Project) -> String {
        let plans = (project.buildPlans ?? []).filter { !$0.isInTrash }.count
        let releases = (project.releases ?? []).filter { !$0.isInTrash }.count
        var line = "- \(title(project.title)) (id: \(project.id)) — \(project.openTaskCount) open tasks, \(plans) plans, \(releases) releases"
        if project.isArchived { line += ", archived" }
        return line
    }

    static func plan(_ plan: BuildPlan) -> String {
        var line = "- \(title(plan.title)) (id: \(plan.id)) — \(plan.status.displayName)"
        if let project = plan.project, !project.isInTrash { line += ", project \(project.title)" }
        if let next = plan.nextAction { line += ", next: \(nextStep(next.label))" }
        return line
    }

    static func issue(_ issue: IssueLog) -> String {
        var line = "- \(title(issue.title)) (id: \(issue.id)) — \(issue.severity.displayName), \(issue.status.displayName)"
        if issue.isTechDebt { line += ", tech debt" }
        if let project = issue.project ?? issue.plan?.project, !project.isInTrash { line += ", project \(project.title)" }
        return line
    }

    static func decision(_ decision: Decision) -> String {
        "- \(title(decision.title)) (id: \(decision.id)) — \(decision.status.displayName), \(day(decision.decidedAt))"
    }

    static func release(_ release: Release) -> String {
        var line = "- \(release.displayTitle) (id: \(release.id)) — \(release.kind.displayName), \(release.status.displayName)"
        if let project = release.project, !project.isInTrash { line += ", project \(project.title)" }
        return line
    }

    // MARK: - Facts worded for Claude

    /// The plan's next step in plain English.
    static func nextStep(_ label: PlanNextAction.Label) -> String {
        switch label {
        case .startShaping: "start shaping"
        case .startBuilding: "start building"
        case .resumeBuilding: "resume building"
        case .moveToHardening: "move to Hardening"
        case .shipIt: "ship it (the Ready to Ship? check)"
        case .fillIn(let section): "fill in \(section.displayName)"
        case .criticalIssues(let count): plural(count, "critical issue")
        case .highIssues(let count): plural(count, "high-severity issue")
        case .openQuestions(let count): plural(count, "open question")
        case .tasksLeft(let count): plural(count, "task") + " left"
        case .finishHardening(let done, let total): "finish hardening (\(done) of \(total))"
        case .openIssues(let count): plural(count, "open issue")
        case .writePhaseSpec(let number): "write the spec for phase \(number)"
        case .startPhase(let number): "start phase \(number)"
        case .finishPhase(let number): "finish phase \(number)"
        case .completePhase(let number): "mark phase \(number) done"
        }
    }

    static func plural(_ count: Int, _ noun: String) -> String {
        "\(count) \(noun)\(count == 1 ? "" : "s")"
    }

    // MARK: - Helpers

    static func list<S: Sequence>(_ lines: S, empty: String) -> String where S.Element == String {
        let joined = lines.joined(separator: "\n")
        return joined.isEmpty ? empty : joined
    }

    static func title(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled" : trimmed
    }

    static func truncated(_ text: String, _ limit: Int) -> String {
        guard text.count > limit else { return text }
        return String(text.prefix(limit)) + "\n\n[… truncated: \(text.count - limit) more characters]"
    }

    /// yyyy-MM-dd in the person's time zone, the same in every language.
    nonisolated static func day(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day().dateSeparator(.dash))
    }

    /// Live rows of a model, newest first by default order of the store.
    static func live<T: PersistentModel & SyncedRecord>(_ type: T.Type, in context: ModelContext) -> [T] {
        ((try? context.fetch(FetchDescriptor<T>())) ?? []).filter { !$0.isInTrash }
    }

    /// The row with `id`, in the Trash or not (a get_… call names one item; it says if it's
    /// in the Trash). Fetching and matching keeps `#Predicate` out of generic code.
    static func find<T: PersistentModel & SyncedRecord>(_ type: T.Type, id: UUID, in context: ModelContext,
                                                        label: String) throws -> T {
        guard let match = ((try? context.fetch(FetchDescriptor<T>())) ?? []).first(where: { $0.id == id }) else {
            throw ConnectorToolError.failed("No \(label) with id \(id).")
        }
        return match
    }

    /// Most severe first, then newest.
    static func sortedIssues(_ issues: [IssueLog]) -> [IssueLog] {
        issues.sorted { lhs, rhs in
            lhs.severity != rhs.severity ? lhs.severity < rhs.severity : lhs.createdAt > rhs.createdAt
        }
    }
}
