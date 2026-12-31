//
//  ReadTools+Dev.swift
//  Connector
//
//  The read tools for the Dev module: build plans, issues, decisions, releases and
//  Constitutions (Phase 9, file 102), ported from Helix 1's Services/HelixConnectorTools.swift.
//  See NorthTraceToolbox.swift for what changed from Helix.
//

import Core
import Foundation
import SwiftData

extension NorthTraceToolbox {

    // MARK: - Build plans

    func listPlans(_ args: ConnectorArguments) throws -> String {
        var plans = ConnectorFormat.live(BuildPlan.self, in: context)
        if let stage = args.string("stage") {
            guard let status = BuildStatus(rawValue: stage.lowercased())
                    ?? BuildStatus.allCases.first(where: { $0.displayName.localizedCaseInsensitiveCompare(stage) == .orderedSame }) else {
                throw ConnectorToolError.failed("stage must be one of \(BuildStatus.allCases.map(\.rawValue).joined(separator: ", ")).")
            }
            plans = plans.filter { $0.status == status }
        }
        if let projectID = try args.optionalUUID("project_id") {
            plans = plans.filter { $0.project?.id == projectID }
        }
        plans.sort { lhs, rhs in
            lhs.status.sortPriority != rhs.status.sortPriority
                ? lhs.status.sortPriority < rhs.status.sortPriority : lhs.updatedAt > rhs.updatedAt
        }
        return ConnectorFormat.list(plans.map(ConnectorFormat.plan), empty: "No build plans.")
    }

    func getPlan(_ args: ConnectorArguments) throws -> String {
        let plan = try ConnectorFormat.find(BuildPlan.self, id: args.requiredUUID("id"), in: context, label: "build plan")
        var facts = ["Stage: \(plan.status.displayName) (\(plan.status.rawValue))",
                     "Next step: \(plan.nextAction.map { ConnectorFormat.nextStep($0.label) } ?? "none, shipped")"]
        if plan.isInTrash { facts.append("In the Trash") }
        if !plan.missingRequiredSections.isEmpty {
            facts.append("Missing: " + plan.missingRequiredSections.map(\.displayName).joined(separator: ", "))
        }
        if let project = plan.project, !project.isInTrash { facts.append("Project: \(project.title) (id: \(project.id))") }
        if let release = plan.release, !release.isInTrash { facts.append("Release: \(release.displayTitle) (id: \(release.id))") }
        if let parent = plan.parent, !parent.isInTrash { facts.append("Part of: \(ConnectorFormat.title(parent.title)) (id: \(parent.id))") }
        if let target = plan.targetShipDate { facts.append("Target ship date: \(ConnectorFormat.day(target))") }
        if let shipped = plan.shippedAt { facts.append("Shipped: \(ConnectorFormat.day(shipped))") }
        let constitution = plan.constitution.flatMap { $0.isInTrash ? nil : $0 }
        facts.append("Constitution: \(constitution.map(\.name) ?? "Default (none picked)")")
        for kind in BuildPlan.Reference.allCases {
            if let value = plan.reference(kind) {
                facts.append("\(kind == .commit ? "Commit" : kind == .pullRequest ? "PR" : "Ticket"): \(value)")
            }
        }

        var out = ["# \(ConnectorFormat.title(plan.title)) (id: \(plan.id))", facts.joined(separator: "\n")]
        for section in PlanSection.allCases {
            let text = plan.text(for: section).trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { out.append("## \(section.displayName)\n\(text)") }
        }
        if !plan.learnings.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            out.append("## Learnings\n\(plan.learnings)")
        }
        let phases = plan.sortedPhases
        if !phases.isEmpty {
            out.append("## Phases\n" + phases.enumerated().map { index, phase in
                var block = "### Phase \(index + 1): \(ConnectorFormat.title(phase.title)) (id: \(phase.id)), \(phase.status.rawValue)"
                if !phase.goal.isEmpty { block += "\nGoal: \(phase.goal)" }
                if !phase.doneWhen.isEmpty { block += "\nDone when:\n\(phase.doneWhen)" }
                let check = phase.checkpoint
                if phase.status != .done {
                    block += "\nCheckpoint: \(check.hasSpec ? "spec written" : "spec missing"), \(ConnectorFormat.plural(check.openCriteria, "Done-when line")) to tick, \(ConnectorFormat.plural(check.openTasks, "task")) to finish"
                }
                return block
            }.joined(separator: "\n\n"))
        }
        out.append("## Tasks\n" + ConnectorFormat.list(plan.sortedTasks.map { task in
            var line = "- [\(task.isCompleted ? "x" : " ")] \(ConnectorFormat.title(task.title)) (id: \(task.id))"
            if let number = task.phase.flatMap({ $0.isInTrash ? nil : $0.number }) { line += ", phase \(number)" }
            if task.isTechDebt { line += ", tech debt" }
            return line
        }, empty: "None."))
        out.append("## Decisions\n" + ConnectorFormat.list(plan.liveDecisions.map(ConnectorFormat.decision), empty: "None."))
        out.append("## Issues\n" + ConnectorFormat.list(plan.liveIssues.map(ConnectorFormat.issue), empty: "None."))
        if !plan.liveChildren.isEmpty {
            out.append("## Smaller plans\n" + ConnectorFormat.list(plan.liveChildren.map(ConnectorFormat.plan), empty: ""))
        }
        if !plan.liveRelatedNotes.isEmpty {
            out.append("## Linked notes\n" + ConnectorFormat.list(plan.liveRelatedNotes.map(ConnectorFormat.note), empty: ""))
        }
        return out.joined(separator: "\n\n")
    }

    // MARK: - Issues

    func listIssues(_ args: ConnectorArguments) throws -> String {
        var issues = ConnectorFormat.live(IssueLog.self, in: context)
        if let projectID = try args.optionalUUID("project_id") {
            let project = try ConnectorFormat.find(Project.self, id: projectID, in: context, label: "project")
            issues = issues.filter { $0.belongs(to: project) }
        }
        if let releaseID = try args.optionalUUID("release_id") {
            issues = issues.filter { $0.release?.id == releaseID }
        }
        switch args.string("status") ?? "unresolved" {
        case "unresolved": issues = issues.filter { $0.status.isOpen }
        case "resolved": issues = issues.filter { !$0.status.isOpen }
        case "all": break
        default: throw ConnectorToolError.failed("status must be unresolved, resolved or all.")
        }
        return ConnectorFormat.list(ConnectorFormat.sortedIssues(issues).map(ConnectorFormat.issue), empty: "No issues.")
    }

    func getIssue(_ args: ConnectorArguments) throws -> String {
        let issue = try ConnectorFormat.find(IssueLog.self, id: args.requiredUUID("id"), in: context, label: "issue")
        var facts = ["Status: \(issue.status.displayName)", "Severity: \(issue.severity.displayName)",
                     "Logged: \(ConnectorFormat.day(issue.createdAt))"]
        if issue.isInTrash { facts.append("In the Trash") }
        if issue.isTechDebt { facts.append("Tech debt") }
        if let resolved = issue.resolvedAt { facts.append("Resolved: \(ConnectorFormat.day(resolved))") }
        if let project = issue.project ?? issue.plan?.project, !project.isInTrash { facts.append("Project: \(project.title) (id: \(project.id))") }
        if let plan = issue.plan, !plan.isInTrash { facts.append("Plan: \(ConnectorFormat.title(plan.title)) (id: \(plan.id))") }
        if let release = issue.release, !release.isInTrash { facts.append("Release: \(release.displayTitle) (id: \(release.id))") }
        if let decision = issue.decision, !decision.isInTrash {
            facts.append("Resolved by decision: \(ConnectorFormat.title(decision.title)) (id: \(decision.id))")
        }
        var out = ["# \(ConnectorFormat.title(issue.title)) (id: \(issue.id))", facts.joined(separator: "\n")]
        if !issue.notes.isEmpty { out.append("## Notes\n\(issue.notes)") }
        if !issue.resolution.isEmpty { out.append("## Resolution\n\(issue.resolution)") }
        return out.joined(separator: "\n\n")
    }

    // MARK: - Decisions

    func listDecisions(_ args: ConnectorArguments) throws -> String {
        var decisions = ConnectorFormat.live(Decision.self, in: context)
        let status = args.string("status") ?? "all"
        if status.lowercased() != "all" {
            guard let wanted = DecisionStatus(matching: status) else {
                throw ConnectorToolError.failed("status must be in effect, replaced, withdrawn or all.")
            }
            decisions = decisions.filter { $0.status == wanted }
        }
        decisions.sort { $0.decidedAt > $1.decidedAt }
        return ConnectorFormat.list(decisions.map(ConnectorFormat.decision), empty: "No decisions.")
    }

    func getDecision(_ args: ConnectorArguments) throws -> String {
        let decision = try ConnectorFormat.find(Decision.self, id: args.requiredUUID("id"), in: context, label: "decision")
        var facts = ["Status: \(decision.status.displayName)", "Decided: \(ConnectorFormat.day(decision.decidedAt))"]
        if decision.isInTrash { facts.append("In the Trash") }
        if let plan = decision.plan, !plan.isInTrash { facts.append("Plan: \(ConnectorFormat.title(plan.title)) (id: \(plan.id))") }
        if let newer = decision.replacedBy, !newer.isInTrash {
            facts.append("Replaced by: \(ConnectorFormat.title(newer.title)) (id: \(newer.id))")
        }
        var out = ["# \(ConnectorFormat.title(decision.title)) (id: \(decision.id))", facts.joined(separator: "\n")]
        if !decision.rationale.isEmpty { out.append("## Why\n\(decision.rationale)") }
        if !decision.alternatives.isEmpty { out.append("## Alternatives considered\n\(decision.alternatives)") }
        if !decision.liveReplaced.isEmpty {
            out.append("## Replaces\n" + ConnectorFormat.list(decision.liveReplaced.map(ConnectorFormat.decision), empty: ""))
        }
        if !decision.liveResolvedIssues.isEmpty {
            out.append("## Resolves issues\n" + ConnectorFormat.list(decision.liveResolvedIssues.map(ConnectorFormat.issue), empty: ""))
        }
        return out.joined(separator: "\n\n")
    }

    // MARK: - Releases

    func listReleases(_ args: ConnectorArguments) throws -> String {
        var releases = ConnectorFormat.live(Release.self, in: context)
        if let projectID = try args.optionalUUID("project_id") {
            releases = releases.filter { $0.project?.id == projectID }
        }
        releases.sort(by: Release.newestFirst)
        return ConnectorFormat.list(releases.map(ConnectorFormat.release), empty: "No releases.")
    }

    func getRelease(_ args: ConnectorArguments) throws -> String {
        let release = try ConnectorFormat.find(Release.self, id: args.requiredUUID("id"), in: context, label: "release")
        let progress = release.checklistProgress
        var facts = ["Kind: \(release.kind.displayName)", "Status: \(release.status.displayName)",
                     "Stage: \(release.stage.rawValue)", "Checklist: \(progress.done) of \(progress.total) done",
                     "Build: \(release.buildNumber)"]
        if release.isInTrash { facts.append("In the Trash") }
        if let project = release.project, !project.isInTrash { facts.append("Project: \(project.title) (id: \(project.id))") }
        if let target = release.targetDate { facts.append("Target date: \(ConnectorFormat.day(target))") }
        if let released = release.releasedAt { facts.append("Released: \(ConnectorFormat.day(released))") }

        var out = ["# \(release.displayTitle) (id: \(release.id))", facts.joined(separator: "\n")]
        if !release.whatsNew.isEmpty { out.append("## What's New (public)\n\(release.whatsNew)") }
        if !release.internalNotes.isEmpty { out.append("## Internal notes\n\(release.internalNotes)") }
        out.append("## Checklist\n" + ConnectorFormat.list(release.sortedChecklist.map {
            "- [\($0.isDone ? "x" : " ")] \($0.title) (id: \($0.id))"
        }, empty: "None."))
        out.append("## Plans\n" + ConnectorFormat.list(release.livePlans.map(ConnectorFormat.plan), empty: "None."))
        out.append("## Issues\n" + ConnectorFormat.list(release.liveIssues.map(ConnectorFormat.issue), empty: "None."))
        let reviews = release.sortedSubmissions.map { submission -> String in
            var line = "- \(ConnectorFormat.day(submission.submittedAt)) build \(submission.buildNumber): \(submission.outcome.displayName) (id: \(submission.id))"
            if !submission.guidelineList.isEmpty { line += ", guidelines \(submission.guidelineList.joined(separator: ", "))" }
            if !submission.appleMessage.isEmpty { line += "\n  Apple: \(submission.appleMessage)" }
            if !submission.resolution.isEmpty { line += "\n  Fix: \(submission.resolution)" }
            return line
        }
        out.append("## App Review\n" + ConnectorFormat.list(reviews, empty: "Not submitted yet."))
        return out.joined(separator: "\n\n")
    }

    // MARK: - Constitutions

    func getConstitution(_ args: ConnectorArguments) throws -> String {
        let all = ConnectorFormat.live(Constitution.self, in: context)
        if let planID = try args.optionalUUID("plan_id") {
            let plan = try ConnectorFormat.find(BuildPlan.self, id: planID, in: context, label: "build plan")
            let applying = Constitution.applying(to: plan.constitution, among: all)
            return applying.isEmpty ? "No Constitution applies to this plan." : applying.map(constitutionBlock).joined(separator: "\n\n")
        }
        let sorted = all.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if let name = args.string("name") {
            guard let match = sorted.first(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) else {
                throw ConnectorToolError.failed("No Constitution named “\(name)”. Constitutions: \(sorted.map(\.name).joined(separator: ", ")).")
            }
            return constitutionBlock(match)
        }
        return ConnectorFormat.list(sorted.map { constitution in
            var line = "- \(constitution.name) (id: \(constitution.id))"
            if constitution.isShared { line += ", Shared" }
            if constitution.isDefault { line += ", Default" }
            if constitution.isEmpty { line += ", empty" }
            return line
        }, empty: "No Constitutions.")
    }

    private func constitutionBlock(_ constitution: Constitution) -> String {
        var lines = ["# Constitution: \(constitution.name)\(constitution.isShared ? " (Shared)" : "")"]
        for (heading, text) in [("Tech stack", constitution.techStack), ("Conventions", constitution.conventions),
                                ("Preferred patterns", constitution.preferredPatterns), ("Constraints", constitution.constraints)]
            where !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("## \(heading)\n\(text)")
        }
        if lines.count == 1 { lines.append("(empty)") }
        return lines.joined(separator: "\n\n")
    }
}
