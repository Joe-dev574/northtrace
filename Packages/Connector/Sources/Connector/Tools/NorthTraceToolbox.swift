//
//  NorthTraceToolbox.swift
//  Connector
//
//  Ported from Helix 1's Services/HelixConnectorTools.swift (Phase 9, file 102; 695 lines),
//  split by area: this file (the tool list, dispatch, status, search and Today),
//  ReadTools+Library (projects, notes, tasks), ReadTools+Dev (plans, issues, decisions,
//  releases, Constitutions), ConnectorFormat and ConnectorArguments. Every tool reads the
//  app's one main context and answers in compact Markdown with ids. The write tools (file 103)
//  are in WriteTools and its area files. Changes from Helix:
//  - Lists leave out the Trash (Helix listed trashed plans, issues, decisions and releases);
//    a get_… call on a trashed item says it's in the Trash.
//  - Notes are read from their stored words (`plainText`, decision BDD0D9DA), after saving
//    what's typed in any open editor (AGENTS: "Save open editors before reading a note").
//  - Filters take the names people see as well as stored values: a decision's "In effect",
//    "Replaced" or "Withdrawn" (DecisionStatus(matching:)). Helix's tool offered
//    active/superseded/revoked, the mismatch decision FA49C76F fixed.
//  - "upcoming" tasks are the next 7 days (decision 8DD62E19); Helix's meant any future date.
//    Today's tasks are the Today screen's own (`TodaySnapshot.dueByToday`).
//  - Today's daily note is found by its day (`Note.daily(for:)`), never by title.
//  - Build plans show their phases (decision F46BF1A1); Constitutions are read through
//    `get_constitution` (Helix's get_project_profile, decision FA49C76F's naming).
//  - The status tool is `northtrace_status`; `search` matches every word, like the app.
//

import Core
import Foundation
import SwiftData

/// NorthTrace's tools, against the app's one main context.
@MainActor
public struct NorthTraceToolbox: ConnectorToolbox {
    let context: ModelContext
    /// This Mac, stamped on note edits so an open editor sees a change it didn't save and
    /// reloads (SyncResolver's edit base). The app passes its own identity.
    let device: DeviceIdentity
    let now: () -> Date

    public init(context: ModelContext, device: DeviceIdentity, now: @escaping () -> Date = { .now }) {
        self.context = context
        self.device = device
        self.now = now
    }

    public var definitions: [[String: Any]] { Self.readDefinitions + Self.writeDefinitions }

    public func call(_ name: String, arguments: [String: Any]) throws -> String {
        let args = ConnectorArguments(arguments)
        switch name {
        case "northtrace_status": return status()
        case "search": return try search(args)
        case "get_today": return today()
        case "list_projects": return listProjects(args)
        case "get_project": return try getProject(args)
        case "list_notes": return try listNotes(args)
        case "get_note": return try getNote(args)
        case "list_tasks": return try listTasks(args)
        case "list_build_plans": return try listPlans(args)
        case "get_build_plan": return try getPlan(args)
        case "list_issues": return try listIssues(args)
        case "get_issue": return try getIssue(args)
        case "list_decisions": return try listDecisions(args)
        case "get_decision": return try getDecision(args)
        case "list_releases": return try listReleases(args)
        case "get_release": return try getRelease(args)
        case "get_constitution": return try getConstitution(args)
        default:
            guard let answer = try callWrite(name, args) else { throw ConnectorToolError.unknownTool(name) }
            return answer
        }
    }

    // MARK: - Definitions

    static var readDefinitions: [[String: Any]] {
        let stages = BuildStatus.allCases.map(\.rawValue)
        return [
            tool("northtrace_status", "NorthTrace status",
                 "Counts of what's in NorthTrace right now. Use it to check the connection."),
            tool("search", "Search NorthTrace",
                 "Search notes, tasks, projects, build plans, issues, decisions and releases. Every word must match. Returns titles with ids.",
                 properties: [
                    "query": ["type": "string", "description": "Words to look for (any case, any accents)."],
                    "kinds": ["type": "array", "items": ["type": "string", "enum": SearchKind.allCases.map(\.rawValue)],
                              "description": "Only these kinds. Default: all."],
                    "limit": ["type": "integer", "description": "Most results per kind (default 10, max 50)."],
                 ], required: ["query"]),
            tool("get_today", "Today", "Today's daily note, and the open tasks that are overdue or due today."),
            tool("list_projects", "List projects", "Projects with open-task, plan and release counts.",
                 properties: ["include_archived": ["type": "boolean", "description": "Include archived projects (default false)."]]),
            tool("get_project", "Get project",
                 "One project: details, open tasks, notes, build plans, open issues and releases.",
                 properties: idProperty("Project id"), required: ["id"]),
            tool("list_notes", "List notes", "Notes, most recently edited first.",
                 properties: [
                    "project_id": ["type": "string", "description": "Only this project's notes."],
                    "limit": ["type": "integer", "description": "Most notes (default 30, max 100)."],
                 ]),
            tool("get_note", "Get note",
                 "A note's words, with its type, project, folder, tags and linked plans. Rich-text notes are given as plain text; Markdown notes as their Markdown.",
                 properties: idProperty("Note id"), required: ["id"]),
            tool("list_tasks", "List tasks", "Tasks (not a build plan's own tasks). Defaults to open tasks.",
                 properties: [
                    "project_id": ["type": "string", "description": "Only this project's tasks."],
                    "status": ["type": "string", "enum": ["open", "completed", "all"], "description": "Default open."],
                    "due": ["type": "string", "enum": ["overdue", "today", "upcoming", "any"],
                            "description": "upcoming = due in the next 7 days. Default any."],
                    "limit": ["type": "integer", "description": "Most tasks (default 50, max 200)."],
                 ]),
            tool("list_build_plans", "List build plans", "Build plans with stage, project and next step.",
                 properties: [
                    "stage": ["type": "string", "enum": stages],
                    "project_id": ["type": "string", "description": "Only this project's plans."],
                 ]),
            tool("get_build_plan", "Get build plan",
                 "A build plan in full: sections, stage, next step, phases, tasks, decisions, issues, linked notes, release and Constitution.",
                 properties: idProperty("Build plan id"), required: ["id"]),
            tool("list_issues", "List issues", "Issues, most severe first. Defaults to unresolved issues.",
                 properties: [
                    "project_id": ["type": "string", "description": "Only issues belonging to this project (directly or through its plans)."],
                    "release_id": ["type": "string", "description": "Only issues found in this release."],
                    "status": ["type": "string", "enum": ["unresolved", "resolved", "all"], "description": "Default unresolved."],
                 ]),
            tool("get_issue", "Get issue", "An issue in full.", properties: idProperty("Issue id"), required: ["id"]),
            tool("list_decisions", "List decisions", "Decisions, newest first.",
                 properties: ["status": ["type": "string", "enum": ["in effect", "replaced", "withdrawn", "all"],
                                         "description": "Default all."]]),
            tool("get_decision", "Get decision",
                 "A decision in full: why, alternatives, its plan, what replaced it and the issues it resolved.",
                 properties: idProperty("Decision id"), required: ["id"]),
            tool("list_releases", "List releases", "App Store releases, newest version first.",
                 properties: ["project_id": ["type": "string", "description": "Only this project's releases."]]),
            tool("get_release", "Get release",
                 "A release in full: status, What's New, internal notes, checklist, plans, issues and App Review history.",
                 properties: idProperty("Release id"), required: ["id"]),
            tool("get_constitution", "Get Constitution",
                 "The rules to follow (tech stack, conventions, preferred patterns, constraints). With plan_id: the Shared Constitution, then the plan's own (or the Default). With name: that one. With neither: list them all.",
                 properties: [
                    "plan_id": ["type": "string", "description": "Build plan id."],
                    "name": ["type": "string", "description": "Constitution name."],
                 ]),
        ]
    }

    static func tool(_ name: String, _ title: String, _ description: String,
                     properties: [String: Any] = [:], required: [String] = [], readOnly: Bool = true) -> [String: Any] {
        var schema: [String: Any] = ["type": "object", "properties": properties]
        if !required.isEmpty { schema["required"] = required }
        return ["name": name, "title": title, "description": description, "inputSchema": schema,
                "annotations": readOnly ? ["readOnlyHint": true]
                    : ["readOnlyHint": false, "destructiveHint": false, "idempotentHint": false]]
    }

    static func idProperty(_ description: String) -> [String: Any] {
        ["id": ["type": "string", "description": description]]
    }

    // MARK: - Status

    private func status() -> String {
        let notes = ConnectorFormat.live(Note.self, in: context).count
        let openTasks = ConnectorFormat.live(UserTask.self, in: context).filter { !$0.isCompleted }.count
        let projects = ConnectorFormat.live(Project.self, in: context).filter { !$0.isArchived }.count
        return """
            Connected to NorthTrace.
            Notes: \(notes)
            Open tasks: \(openTasks)
            Projects: \(projects)
            Build plans: \(ConnectorFormat.live(BuildPlan.self, in: context).count)
            Issues: \(ConnectorFormat.live(IssueLog.self, in: context).count)
            Decisions: \(ConnectorFormat.live(Decision.self, in: context).count)
            Releases: \(ConnectorFormat.live(Release.self, in: context).count)
            """
    }

    // MARK: - Search

    enum SearchKind: String, CaseIterable {
        case note, task, project, plan, issue, decision, release
    }

    private func search(_ args: ConnectorArguments) throws -> String {
        let query = try args.requiredString("query")
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let limit = args.int("limit", default: 10, max: 50)
        let kinds = Set(args.stringArray("kinds").compactMap(SearchKind.init(rawValue:)))
        func wants(_ kind: SearchKind) -> Bool { kinds.isEmpty || kinds.contains(kind) }
        func hit(_ fields: [String]) -> Bool {
            let text = fields.joined(separator: "\n")
            return words.allSatisfy { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
        func hit(_ matches: (String) -> Bool) -> Bool { words.allSatisfy(matches) }

        NoteEditorSession.saveAllOpenEdits()
        var sections: [String] = []
        func add(_ heading: String, _ lines: [String]) {
            guard !lines.isEmpty else { return }
            sections.append("## \(heading)\n" + lines.prefix(limit).joined(separator: "\n"))
        }
        if wants(.note) {
            add("Notes", ConnectorFormat.live(Note.self, in: context)
                .filter { hit([$0.title, $0.plainText]) }
                .sorted { $0.updatedAt > $1.updatedAt }.map(ConnectorFormat.note))
        }
        if wants(.task) {
            add("Tasks", ConnectorFormat.live(UserTask.self, in: context)
                .filter { hit([$0.title, $0.details ?? ""]) }.map(ConnectorFormat.task))
        }
        if wants(.project) {
            add("Projects", ConnectorFormat.live(Project.self, in: context)
                .filter { hit([$0.title, $0.subtitle ?? ""]) }.map(ConnectorFormat.project))
        }
        if wants(.plan) {
            add("Build plans", ConnectorFormat.live(BuildPlan.self, in: context).filter { hit($0.matches(query:)) }.map(ConnectorFormat.plan))
        }
        if wants(.issue) {
            add("Issues", ConnectorFormat.live(IssueLog.self, in: context).filter { hit($0.matches(query:)) }.map(ConnectorFormat.issue))
        }
        if wants(.decision) {
            add("Decisions", ConnectorFormat.live(Decision.self, in: context).filter { hit($0.matches(query:)) }.map(ConnectorFormat.decision))
        }
        if wants(.release) {
            add("Releases", ConnectorFormat.live(Release.self, in: context).filter { hit($0.matches(query:)) }.map(ConnectorFormat.release))
        }
        return sections.isEmpty ? "Nothing in NorthTrace matches “\(query)”." : sections.joined(separator: "\n\n")
    }

    // MARK: - Today

    private func today() -> String {
        let date = now()
        NoteEditorSession.saveAllOpenEdits()
        var out = ["# Today: \(ConnectorFormat.day(date))"]
        if let note = Note.daily(for: date, in: context), !note.isInTrash {
            let words = note.plainText.isEmpty ? "(empty)" : ConnectorFormat.truncated(note.plainText, 4_000)
            out.append("## Daily note (id: \(note.id))\n" + words)
        } else {
            out.append("## Daily note\nNo daily note yet today.")
        }
        let due = TodaySnapshot.dueByToday(ConnectorFormat.live(UserTask.self, in: context), now: date)
        let overdue = due.filter { $0.isOverdue(now: Calendar.current.startOfDay(for: date)) }
        let dueToday = due.filter { !overdue.contains($0) }
        out.append("## Overdue tasks\n" + ConnectorFormat.list(overdue.map(ConnectorFormat.task), empty: "None."))
        out.append("## Due today\n" + ConnectorFormat.list(dueToday.map(ConnectorFormat.task), empty: "None."))
        return out.joined(separator: "\n\n")
    }
}
