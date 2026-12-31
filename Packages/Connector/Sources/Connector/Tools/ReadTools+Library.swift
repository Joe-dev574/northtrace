//
//  ReadTools+Library.swift
//  Connector
//
//  The read tools for projects, notes and tasks (Phase 9, file 102), ported from Helix 1's
//  Services/HelixConnectorTools.swift. See NorthTraceToolbox.swift for what changed from Helix.
//

import Core
import Foundation
import SwiftData

extension NorthTraceToolbox {

    // MARK: - Projects

    func listProjects(_ args: ConnectorArguments) -> String {
        let includeArchived = args.bool("include_archived")
        let projects = ConnectorFormat.live(Project.self, in: context)
            .filter { includeArchived || !$0.isArchived }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        return ConnectorFormat.list(projects.map(ConnectorFormat.project), empty: "No projects.")
    }

    func getProject(_ args: ConnectorArguments) throws -> String {
        let project = try ConnectorFormat.find(Project.self, id: args.requiredUUID("id"), in: context, label: "project")
        var out = ["# \(ConnectorFormat.title(project.title)) (id: \(project.id))"]
        var facts: [String] = []
        if project.isInTrash { facts.append("In the Trash") }
        if let subtitle = project.subtitle, !subtitle.isEmpty { facts.append("Subtitle: \(subtitle)") }
        if let phase = project.phase, !phase.isEmpty { facts.append("Phase: \(phase)") }
        if let target = project.targetDate { facts.append("Target date: \(ConnectorFormat.day(target))") }
        if project.isArchived { facts.append("Archived") }
        if !facts.isEmpty { out.append(facts.joined(separator: "\n")) }

        let tasks = (project.tasks ?? []).filter { !$0.isInTrash && !$0.isCompleted }
        out.append("## Open tasks (\(tasks.count))\n" + ConnectorFormat.list(tasks.prefix(30).map(ConnectorFormat.task), empty: "None."))
        let notes = (project.notes ?? []).filter { !$0.isInTrash }.sorted { $0.updatedAt > $1.updatedAt }
        out.append("## Notes (\(notes.count))\n" + ConnectorFormat.list(notes.prefix(30).map(ConnectorFormat.note), empty: "None."))
        let plans = (project.buildPlans ?? []).filter { !$0.isInTrash }
        out.append("## Build plans\n" + ConnectorFormat.list(plans.map(ConnectorFormat.plan), empty: "None."))
        let issues = ConnectorFormat.live(IssueLog.self, in: context).filter { $0.belongs(to: project) && $0.status.isOpen }
        out.append("## Open issues\n" + ConnectorFormat.list(ConnectorFormat.sortedIssues(issues).map(ConnectorFormat.issue), empty: "None."))
        let releases = (project.releases ?? []).filter { !$0.isInTrash }.sorted(by: Release.newestFirst)
        out.append("## Releases\n" + ConnectorFormat.list(releases.map(ConnectorFormat.release), empty: "None."))
        return out.joined(separator: "\n\n")
    }

    // MARK: - Notes

    func listNotes(_ args: ConnectorArguments) throws -> String {
        let limit = args.int("limit", default: 30, max: 100)
        var notes = ConnectorFormat.live(Note.self, in: context)
        if let projectID = try args.optionalUUID("project_id") {
            notes = notes.filter { $0.project?.id == projectID }
        }
        notes.sort { $0.updatedAt > $1.updatedAt }
        return ConnectorFormat.list(notes.prefix(limit).map(ConnectorFormat.note), empty: "No notes.")
    }

    func getNote(_ args: ConnectorArguments) throws -> String {
        let note = try ConnectorFormat.find(Note.self, id: args.requiredUUID("id"), in: context, label: "note")
        // The editor saves typing after a pause; read what's on screen, not the last save.
        NoteEditorSession.saveOpenEdits(of: note.id)
        var facts = ["Type: \(note.type.displayName)", "Updated: \(ConnectorFormat.day(note.updatedAt))"]
        if note.isInTrash { facts.append("In the Trash") }
        if let key = note.dailyKey { facts.append("Daily note for \(key)") }
        if let project = note.project, !project.isInTrash { facts.append("Project: \(project.title) (id: \(project.id))") }
        if let folder = note.folder, !folder.isInTrash { facts.append("Folder: \(folder.name)") }
        let tags = note.sortedTags.filter { !$0.isInTrash }.map(\.name)
        if !tags.isEmpty { facts.append("Tags: \(tags.joined(separator: ", "))") }
        if let source = note.sourceURL, !source.isEmpty { facts.append("Source: \(source)") }
        let plans = (note.linkedPlans ?? []).filter { !$0.isInTrash }
        if !plans.isEmpty {
            facts.append("Linked plans: " + plans.map { "\(ConnectorFormat.title($0.title)) (id: \($0.id))" }.joined(separator: "; "))
        }
        let pictures = (note.attachments ?? []).filter { !$0.isInTrash }.count
        if pictures > 0 { facts.append("Pictures and files: \(pictures) (not included as text)") }
        let words = note.plainText
        return """
            # \(ConnectorFormat.title(note.title)) (id: \(note.id))
            \(facts.joined(separator: "\n"))

            \(words.isEmpty ? "(empty)" : ConnectorFormat.truncated(words, 50_000))
            """
    }

    // MARK: - Tasks

    func listTasks(_ args: ConnectorArguments) throws -> String {
        let date = now()
        let calendar = Calendar.current
        let limit = args.int("limit", default: 50, max: 200)
        var tasks = ConnectorFormat.live(UserTask.self, in: context)
        if let projectID = try args.optionalUUID("project_id") {
            tasks = tasks.filter { $0.project?.id == projectID }
        }
        switch args.string("status") ?? "open" {
        case "open": tasks = tasks.filter { !$0.isCompleted }
        case "completed": tasks = tasks.filter(\.isCompleted)
        case "all": break
        default: throw ConnectorToolError.failed("status must be open, completed or all.")
        }
        let startOfToday = calendar.startOfDay(for: date)
        switch args.string("due") ?? "any" {
        case "overdue": tasks = tasks.filter { ($0.dueDate.map { $0 < startOfToday }) ?? false }
        case "today": tasks = tasks.filter { $0.dueDate.map { calendar.isDate($0, inSameDayAs: date) } ?? false }
        case "upcoming": tasks = tasks.filter { $0.isUpcoming(now: date, calendar: calendar) }
        case "any": break
        default: throw ConnectorToolError.failed("due must be overdue, today, upcoming or any.")
        }
        tasks.sort { lhs, rhs in
            let (left, right) = (lhs.dueDate ?? .distantFuture, rhs.dueDate ?? .distantFuture)
            return left != right ? left < right : lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
        return ConnectorFormat.list(tasks.prefix(limit).map(ConnectorFormat.task), empty: "No tasks.")
    }
}
