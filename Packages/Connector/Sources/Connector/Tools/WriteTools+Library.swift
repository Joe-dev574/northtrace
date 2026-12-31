//
//  WriteTools+Library.swift
//  Connector
//
//  The write tools for notes, tasks and the Trash (Phase 9, file 103), from Helix 1's
//  Services/HelixConnectorNoteTools.swift. See WriteTools.swift for the rules. Changes from
//  Helix besides those:
//  - The open-editor handshake is NorthTrace's own: `NoteEditorSession.saveOpenEdits(of:)`
//    saves what's typed before the note is read or changed (Helix posted
//    noteWillChangeExternally), and the change itself goes through `Note.edit(…)` with this
//    Mac's device stamp, so an open editor sees an edit it didn't save and reloads (Helix
//    posted noteDidChangeExternally, with the note's id in the notification).
//  - Rich-text notes are changed through their stored meaning (`NoteBodyEdits`): adding text
//    keeps every format and picture. A whole-text replace is
//    refused while the note shows pictures, since Claude's text can't carry their anchors
//    (Helix asked for its `[helix-image:…]` markers to be kept), and refused while it has
//    formatting unless the person agreed (`discard_formatting`), as in Helix.
//  - Tasks reach Apple Reminders through the usual sync after a save; Helix pushed each one.
//  - Moving to the Trash covers Dev records too (a plan goes with its tasks, decision
//    9CE7EC8C). Dropped: file-linked notes and the old RTFD format (NorthTrace has neither).
//

import Core
import Editor
import Foundation
import SwiftData

extension NorthTraceToolbox {

    static var libraryWriteDefinitions: [[String: Any]] {
        let priorities = TaskPriority.allCases.map { "\($0)" }
        return [
            write("create_note", "Create note",
                  "Creates a note. 'note' and 'brainstorm' notes are Markdown and keep the text as written; 'compose' (rich text) shows it as plain paragraphs.",
                  properties: [
                    "title": text("Note title."), "text": text("Body text (Markdown for Markdown notes)."),
                    "type": oneOf(NoteType.allCases.map(\.rawValue), "Default note (Markdown)."),
                    "project_id": text("Project to file it under."), "folder_id": text("Folder to file it in."),
                  ], required: ["title"]),
            write("append_to_note", "Add to note",
                  "Adds text to the end of a note as new paragraphs, keeping its formatting and pictures. Safe while the note is open in NorthTrace.",
                  properties: ["id": text("Note id."), "text": text("Text to add.")], required: ["id", "text"]),
            write("update_note", "Edit note",
                  "Renames a note, files it in a project or folder (empty removes it), and/or replaces its whole text. Read it first with get_note. A rich-text note's text can't be replaced while it shows pictures, and replacing it removes its formatting, so that's refused unless discard_formatting is true: set that only after the user agrees. Prefer append_to_note for adding. Ask the user before replacing a note's whole text.",
                  properties: [
                    "id": text("Note id."), "title": text("New title."), "text": text("New full text."),
                    "project_id": text("Project id, or empty."), "folder_id": text("Folder id, or empty."),
                    "discard_formatting": flag("Replace a formatted rich-text note's text anyway. Only after the user agrees."),
                  ], required: ["id"]),
            write("create_task", "Create task", "Creates a task (not a build plan's own task).",
                  properties: [
                    "title": text("Task title."), "details": text("Details."),
                    "due": text("Due date YYYY-MM-DD, optionally with a time: 'YYYY-MM-DD HH:mm'."),
                    "project_id": text("Project id."), "flagged": flag("Flag it."),
                    "priority": oneOf(priorities, "Default low."), "note_id": text("Link the task to this note."),
                  ], required: ["title"]),
            write("update_task", "Edit task", "Changes a task's title, details, due date, project, flag or priority.",
                  properties: [
                    "id": text("Task id."), "title": text("New title."), "details": text("New details."),
                    "due": text("YYYY-MM-DD or 'YYYY-MM-DD HH:mm', or empty to clear."),
                    "project_id": text("Project id, or empty."), "flagged": flag("Flagged."),
                    "priority": oneOf(priorities, "Priority."),
                  ], required: ["id"]),
            write("set_task_done", "Complete task", "Marks a task done (or not done).",
                  properties: ["id": text("Task id."), "done": flag("Default true.")], required: ["id"]),
            write("move_to_trash", "Move to Trash",
                  "Moves a note, task, build plan (with its tasks), issue, decision or release to NorthTrace's Trash. It can be restored from the Trash for 7 days. Ask the user first.",
                  properties: [
                    "kind": oneOf(["note", "task", "plan", "issue", "decision", "release"], "What it is."),
                    "id": text("Its id."),
                  ], required: ["kind", "id"]),
        ]
    }

    func callLibraryWrite(_ name: String, _ args: ConnectorArguments) throws -> String? {
        switch name {
        case "create_note": try createNote(args)
        case "append_to_note": try appendToNote(args)
        case "update_note": try updateNote(args)
        case "create_task": try createTask(args)
        case "update_task": try updateTask(args)
        case "set_task_done": try setTaskDone(args)
        case "move_to_trash": try moveToTrash(args)
        default: nil
        }
    }

    // MARK: - Notes

    /// Writes `words` as a note's whole body: Markdown as written, rich text as plain paragraphs.
    private func setBody(of note: Note, to words: String) {
        if note.type.isMarkdown {
            note.edit(markdown: words, by: device, at: now())
        } else {
            let stored = NoteBodyEdits.plain(words)
            note.edit(content: stored.content, plainText: stored.plainText, by: device, at: now())
        }
    }

    private func createNote(_ args: ConnectorArguments) throws -> String {
        let title = try args.requiredString("title")
        let type = try args.choice("type", NoteType.self, displayName: \.displayName) ?? .note
        let project = try writable(Project.self, "project_id", args, label: "project")
        let folder = try writable(Folder.self, "folder_id", args, label: "folder")
        return try change("Create Note") {
            let note = Note.makeNew(type: type, in: folder, project: project, context: context)
            note.rename(to: title, at: now())
            if let words = args.untrimmedText("text"), !words.isEmpty { setBody(of: note, to: words) }
            return "Created \(type.isMarkdown ? "Markdown" : "rich-text") note “\(ConnectorFormat.title(title))” (id: \(note.id))."
        }
    }

    /// The note with `id`, after saving what's typed in any editor showing it (the first half
    /// of the open-editor handshake; the editor reloads when it sees the change).
    private func liveNote(_ args: ConnectorArguments) throws -> Note {
        let note = try writable(Note.self, id: args.requiredUUID("id"), label: "note")
        NoteEditorSession.saveOpenEdits(of: note.id)
        return note
    }

    private func appendToNote(_ args: ConnectorArguments) throws -> String {
        let note = try liveNote(args)
        guard let addition = args.untrimmedText("text"),
              !addition.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ConnectorToolError.failed("Missing text.")
        }
        return try change("Add to Note") {
            if note.type.isMarkdown {
                // Markdown keeps a blank line between paragraphs.
                let existing = note.content.trimmingCharacters(in: .newlines)
                note.edit(markdown: existing.isEmpty ? addition : existing + "\n\n" + addition, by: device, at: now())
            } else {
                let stored = NoteBodyEdits.appending(addition, to: note.content)
                note.edit(content: stored.content, plainText: stored.plainText, by: device, at: now())
            }
            return "Added to “\(ConnectorFormat.title(note.title))”."
        }
    }

    private func updateNote(_ args: ConnectorArguments) throws -> String {
        let note = try liveNote(args)
        let title = args.text("title")
        let words = args.untrimmedText("text")
        let project = try clearable(Project.self, "project_id", args, label: "project")
        let folder = try clearable(Folder.self, "folder_id", args, label: "folder")
        if words != nil, !note.type.isMarkdown {
            let pictures = NoteBodyEdits.pictureCount(in: note.content)
            if pictures > 0 {
                throw ConnectorToolError.failed("“\(note.title)” shows \(ConnectorFormat.plural(pictures, "picture")), which replacing its whole text would remove. Use append_to_note, or ask the user to make this change in NorthTrace.")
            }
            let atRisk = NoteBodyEdits.formatting(in: note.content)
            if !atRisk.isEmpty, args.optionalBool("discard_formatting") != true {
                throw ConnectorToolError.failed("“\(note.title)” has formatting that replacing its whole text would remove: \(atRisk.map(Self.words).joined(separator: ", ")). Use append_to_note, or ask the user; only if they agree to lose it, call update_note again with discard_formatting: true.")
            }
        }
        return try change("Edit Note") {
            var changed: [String] = []
            if let title, !title.isEmpty { note.rename(to: title, at: now()); changed.append("title") }
            if let words { setBody(of: note, to: words); changed.append("text") }
            if let project { note.assign(to: project); changed.append("project") }
            if let folder { note.file(in: folder); changed.append("folder") }
            return Self.updated(changed, on: note.title)
        }
    }

    private static func words(_ formatting: NoteBodyEdits.Formatting) -> String {
        switch formatting {
        case .codeBlocks: "code blocks"
        default: formatting.rawValue
        }
    }

    // MARK: - Tasks

    private func priority(_ args: ConnectorArguments) throws -> TaskPriority? {
        try args.choice("priority", TaskPriority.allCases) { ["\($0)"] }
    }

    private func createTask(_ args: ConnectorArguments) throws -> String {
        let title = try args.requiredString("title")
        let due = try args.optionalDueDate("due") ?? nil
        let priority = try priority(args) ?? .defaultPriority
        let project = try writable(Project.self, "project_id", args, label: "project")
        let note = try writable(Note.self, "note_id", args, label: "note")
        return try change("Create Task") {
            guard let task = UserTask.makeNew(titled: title, in: .all, dueDate: due, priority: priority,
                                              project: project ?? note?.project, context: context) else { return "" }
            if let details = args.text("details") { task.setDetails(details, at: now()) }
            if args.bool("flagged") { task.setFlagged(true, at: now()) }
            if let note { task.link(note) }
            let when = task.dueDate.map { ", due \(ConnectorFormat.day($0))" } ?? ""
            return "Created task “\(ConnectorFormat.title(title))” (id: \(task.id))\(when)."
        }
    }

    private func liveTask(_ args: ConnectorArguments) throws -> UserTask {
        try writable(UserTask.self, id: args.requiredUUID("id"), label: "task")
    }

    private func updateTask(_ args: ConnectorArguments) throws -> String {
        let task = try liveTask(args)
        let title = args.text("title")
        if title?.isEmpty == true { throw ConnectorToolError.failed("title can't be empty.") }
        let due = try args.optionalDueDate("due")
        let priority = try priority(args)
        let project = try clearable(Project.self, "project_id", args, label: "project")
        return try change("Edit Task") {
            var changed: [String] = []
            if let title { task.rename(to: title, at: now()); changed.append("title") }
            if let details = args.untrimmedText("details") { task.setDetails(details, at: now()); changed.append("details") }
            if let due { task.setDueDate(due, at: now()); changed.append("due date") }
            if let project { task.assign(to: project); changed.append("project") }
            if let flagged = args.optionalBool("flagged") { task.setFlagged(flagged, at: now()); changed.append("flag") }
            if let priority, priority != task.priority { task.priority = priority; changed.append("priority") }
            return Self.updated(changed, on: task.title)
        }
    }

    private func setTaskDone(_ args: ConnectorArguments) throws -> String {
        let task = try liveTask(args)
        let done = args.optionalBool("done") ?? true
        return try change(done ? "Complete Task" : "Reopen Task") {
            if done { task.complete(at: now()) } else { task.reopen(at: now()) }
            return "“\(ConnectorFormat.title(task.title))” is now \(done ? "done" : "not done")."
        }
    }

    // MARK: - Trash

    private func moveToTrash(_ args: ConnectorArguments) throws -> String {
        let id = try args.requiredUUID("id")
        let record: any SyncedRecord
        let name: String
        switch try args.requiredString("kind").lowercased() {
        case "note":
            let note = try ConnectorFormat.find(Note.self, id: id, in: context, label: "note")
            NoteEditorSession.saveOpenEdits(of: note.id)
            (record, name) = (note, note.title)
        case "task":
            let task = try ConnectorFormat.find(UserTask.self, id: id, in: context, label: "task")
            (record, name) = (task, task.title)
        case "plan":
            let plan = try ConnectorFormat.find(BuildPlan.self, id: id, in: context, label: "build plan")
            (record, name) = (plan, plan.title)
        case "issue":
            let issue = try ConnectorFormat.find(IssueLog.self, id: id, in: context, label: "issue")
            (record, name) = (issue, issue.title)
        case "decision":
            let decision = try ConnectorFormat.find(Decision.self, id: id, in: context, label: "decision")
            (record, name) = (decision, decision.title)
        case "release":
            let release = try ConnectorFormat.find(Release.self, id: id, in: context, label: "release")
            (record, name) = (release, release.displayTitle)
        default:
            throw ConnectorToolError.failed("kind must be note, task, plan, issue, decision or release.")
        }
        let shown = ConnectorFormat.title(name)
        guard !record.isInTrash else { return "“\(shown)” is already in the Trash." }
        return try change("Move to Trash") {
            // A plan goes with its live tasks; everything else goes on its own.
            DevTrash.moveToTrash(record, at: now())
            return "Moved “\(shown)” to the Trash. It can be restored from the Trash in NorthTrace for 7 days."
        }
    }
}
