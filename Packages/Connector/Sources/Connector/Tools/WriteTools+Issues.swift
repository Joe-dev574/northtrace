//
//  WriteTools+Issues.swift
//  Connector
//
//  The write tools for issues and decisions (Phase 9, file 103), from Helix 1's
//  HelixConnectorDevTools.swift. See WriteTools.swift for the rules. Changes from Helix
//  besides those:
//  - Statuses take the names people see: an issue's "Open", "Investigating", "Resolved"; a
//    decision's "In effect", "Withdrawn" (DecisionStatus(matching:), decision FA49C76F).
//  - New: an issue's title, tech-debt flag and plan, project or release can change; a decision
//    can be edited, withdrawn, reinstated or replaced by another, as on the decision screen.
//

import Core
import Foundation
import SwiftData

extension NorthTraceToolbox {

    private static var severityNames: [String] { IssueSeverity.allCases.map { $0.displayName.lowercased() } }

    static var issueWriteDefinitions: [[String: Any]] {
        [
            write("create_issue", "Log issue",
                  "Logs an issue. Link it to a plan, project and/or release when you know them; the project defaults to the plan's or release's.",
                  properties: [
                    "title": text("Short description."), "notes": text("Steps to reproduce, details."),
                    "severity": oneOf(severityNames, "Default medium."), "tech_debt": flag("Flag as tech debt."),
                    "plan_id": text("Build plan id."), "project_id": text("Project id."), "release_id": text("Release id."),
                  ], required: ["title"]),
            write("update_issue", "Update issue",
                  "Changes an issue's status, severity, title or links, adds to its notes, or resolves it. Resolving needs a resolution saying how it was fixed. Empty plan_id, project_id, release_id or decision_id removes that link.",
                  properties: [
                    "id": text("Issue id."), "title": text("New title."),
                    "status": oneOf(IssueStatus.allCases.map(\.rawValue), "New status."),
                    "resolution": text("How it was fixed."), "severity": oneOf(severityNames, "New severity."),
                    "append_notes": text("Text added to the end of the notes."), "tech_debt": flag("Tech debt."),
                    "decision_id": text("Decision that resolved it."), "plan_id": text("Build plan id."),
                    "project_id": text("Project id."), "release_id": text("Release id."),
                  ], required: ["id"]),
            write("create_decision", "Record decision",
                  "Records a decision (in effect) with its reasoning, optionally for a plan, resolving issues, or replacing an older decision.",
                  properties: [
                    "title": text("The decision."), "rationale": text("Why."), "alternatives": text("Options considered and rejected."),
                    "plan_id": text("Build plan id."), "resolves_issue_ids": ids("Issue ids this decision resolves."),
                    "replaces_id": text("An older decision this one replaces."),
                  ], required: ["title", "rationale"]),
            write("update_decision", "Update decision",
                  "Edits a decision, links the issues it resolved, or changes its status: 'withdrawn' (dropped, nothing in its place) or 'in effect' (reinstated). To replace it, pass replaced_by_id. Ask the user before retiring a decision.",
                  properties: [
                    "id": text("Decision id."), "title": text("New title."), "rationale": text("Why."),
                    "alternatives": text("Alternatives."), "plan_id": text("Build plan id, or empty."),
                    "status": oneOf(["in effect", "withdrawn"], "New status."),
                    "replaced_by_id": text("The newer decision that replaces this one."),
                    "resolves_issue_ids": ids("Issue ids this decision resolves (added to any already linked)."),
                  ], required: ["id"]),
        ]
    }

    func callIssueWrite(_ name: String, _ args: ConnectorArguments) throws -> String? {
        switch name {
        case "create_issue": try createIssue(args)
        case "update_issue": try updateIssue(args)
        case "create_decision": try createDecision(args)
        case "update_decision": try updateDecision(args)
        default: nil
        }
    }

    private func severity(_ args: ConnectorArguments) throws -> IssueSeverity? {
        try args.choice("severity", IssueSeverity.allCases) { [$0.displayName, String($0.rawValue)] }
    }

    private func issues(_ args: ConnectorArguments, _ key: String) throws -> [IssueLog] {
        try args.uuidArray(key).map { try writable(IssueLog.self, id: $0, label: "issue") }
    }

    // MARK: - Issues

    private func createIssue(_ args: ConnectorArguments) throws -> String {
        let title = try args.requiredString("title")
        let severity = try severity(args) ?? .defaultSeverity
        let plan = try writable(BuildPlan.self, "plan_id", args, label: "build plan")
        let project = try writable(Project.self, "project_id", args, label: "project")
        let release = try writable(Release.self, "release_id", args, label: "release")
        return try change("Log Issue") {
            let owner = project ?? plan?.project ?? release?.project
            guard let issue = IssueLog.makeNew(titled: title, severity: severity, isTechDebt: args.bool("tech_debt"),
                                               project: owner.flatMap { $0.isInTrash ? nil : $0 }, context: context)
            else { return "" }
            if let notes = args.text("notes") { issue.setNotes(notes, at: now()) }
            if let plan { issue.link(to: plan) }
            if let release { issue.link(release: release) }
            return "Logged issue “\(ConnectorFormat.title(title))” (id: \(issue.id)), \(issue.severity.displayName)."
        }
    }

    private func updateIssue(_ args: ConnectorArguments) throws -> String {
        let issue = try writable(IssueLog.self, id: args.requiredUUID("id"), label: "issue")
        let title = args.text("title")
        if title?.isEmpty == true { throw ConnectorToolError.failed("title can't be empty.") }
        let status = try args.choice("status", IssueStatus.self, displayName: \.displayName)
        let resolution = args.string("resolution")
        if status == .resolved, resolution == nil, issue.resolution.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw ConnectorToolError.failed("Say how it was fixed: pass resolution when resolving.")
        }
        let severity = try severity(args)
        let decision = try clearable(Decision.self, "decision_id", args, label: "decision")
        let plan = try clearable(BuildPlan.self, "plan_id", args, label: "build plan")
        let project = try clearable(Project.self, "project_id", args, label: "project")
        let release = try clearable(Release.self, "release_id", args, label: "release")
        return try change("Edit Issue") {
            let date = now()
            var changed: [String] = []
            if let title { issue.rename(to: title, at: date); changed.append("title") }
            if let appended = args.string("append_notes") {
                let existing = issue.notes.trimmingCharacters(in: .whitespacesAndNewlines)
                issue.setNotes(existing.isEmpty ? appended : existing + "\n\n" + appended, at: date)
                changed.append("notes")
            }
            if let severity { issue.severity = severity; changed.append("severity") }
            if let debt = args.optionalBool("tech_debt") { issue.setTechDebt(debt, at: date); changed.append("tech debt") }
            if let decision { issue.link(decision: decision); changed.append("decision") }
            if let plan { issue.link(to: plan); changed.append("plan") }
            if let project { issue.assign(to: project); changed.append("project") }
            if let release { issue.link(release: release); changed.append("release") }
            if status == .resolved {
                issue.resolve(with: resolution, at: date)
                changed.append("status")
            } else {
                if let resolution { issue.setResolution(resolution, at: date); changed.append("resolution") }
                if let status { issue.setStatus(status, at: date); changed.append("status") }
            }
            guard !changed.isEmpty else { return Self.updated([], on: issue.title) }
            return Self.updated(changed, on: issue.title) + " It's \(issue.status.displayName), \(issue.severity.displayName)."
        }
    }

    // MARK: - Decisions

    private func createDecision(_ args: ConnectorArguments) throws -> String {
        let title = try args.requiredString("title")
        let rationale = try args.requiredString("rationale")
        let plan = try writable(BuildPlan.self, "plan_id", args, label: "build plan")
        let resolved = try issues(args, "resolves_issue_ids")
        let older = try writable(Decision.self, "replaces_id", args, label: "decision")
        return try change("Record Decision") {
            guard let decision = Decision.makeNew(titled: title, rationale: rationale, plan: plan, context: context, at: now())
            else { return "" }
            if let alternatives = args.text("alternatives") { decision.setAlternatives(alternatives, at: now()) }
            for issue in resolved { issue.link(decision: decision) }
            older?.replace(with: decision, at: now())
            var message = "Recorded decision “\(ConnectorFormat.title(title))” (id: \(decision.id))."
            if let older { message += " “\(older.title)” is now Replaced." }
            return message
        }
    }

    private func updateDecision(_ args: ConnectorArguments) throws -> String {
        let decision = try writable(Decision.self, id: args.requiredUUID("id"), label: "decision")
        let title = args.text("title")
        if title?.isEmpty == true { throw ConnectorToolError.failed("title can't be empty.") }
        let status: DecisionStatus? = try args.string("status").map { text in
            guard let status = DecisionStatus(matching: text), status != .replaced else {
                throw ConnectorToolError.failed("status must be 'in effect' or 'withdrawn'; to replace it, pass replaced_by_id.")
            }
            return status
        }
        let newer = try writable(Decision.self, "replaced_by_id", args, label: "decision")
        if newer === decision { throw ConnectorToolError.failed("A decision can't replace itself.") }
        if newer != nil, status != nil { throw ConnectorToolError.failed("Pass status or replaced_by_id, not both.") }
        let plan = try clearable(BuildPlan.self, "plan_id", args, label: "build plan")
        let resolved = try issues(args, "resolves_issue_ids")
        return try change("Edit Decision") {
            let date = now()
            var changed: [String] = []
            if let title { decision.rename(to: title, at: date); changed.append("title") }
            if let rationale = args.text("rationale") { decision.setRationale(rationale, at: date); changed.append("rationale") }
            if let alternatives = args.text("alternatives") { decision.setAlternatives(alternatives, at: date); changed.append("alternatives") }
            if let plan { decision.link(to: plan); changed.append("plan") }
            for issue in resolved { issue.link(decision: decision) }
            if !resolved.isEmpty { changed.append("resolved issues") }
            if let newer { decision.replace(with: newer, at: date); changed.append("status") }
            switch status {
            case .withdrawn?: decision.withdraw(at: date); changed.append("status")
            case .inEffect?: decision.reinstate(at: date); changed.append("status")
            default: break
            }
            guard !changed.isEmpty else { return Self.updated([], on: decision.title) }
            return Self.updated(changed, on: decision.title) + " It's \(decision.status.displayName)."
        }
    }
}
