//
//  Note+Tasks.swift
//  Core
//
//  Ported from Helix 1's NoteChecklistActions.swift (Phase 5, file 58): turning a note's
//  checklist item into a task. Changes from Helix:
//  - The task links to the note on both sides (`UserTask.link`) and joins the note's project
//    through `assign`; Helix appended the note to the task's list only and set
//    `note.updatedAt` by hand.
//  - Ticking the item is the editor's text edit (`NoteChecklist` / `MarkdownChecklist` in
//    Editor), made in the same undo step by the caller, so the note's text changes in one place.
//  - Tasks found in the note (`NoteTaskExtractor`, file 78) are made together, after the
//    person reviews them, with their dates and Send to Reminders choice (`makeTasks`).
//    Helix made each with its own save and pushed it to Reminders, or marked it "local only".
//

import Foundation

extension Note {

    /// Makes a task from a checklist item's words, linked to this note and in its project.
    /// Blank words make nothing.
    @discardableResult
    public func makeTask(titled title: String, at date: Date = .now) -> UserTask? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let task = UserTask(title: trimmed)
        modelContext?.insert(task)
        task.assign(to: project)
        task.link(self)
        touch(at: date)
        return task
    }

    /// What the person confirmed for one found task.
    public struct ReviewedTask: Equatable, Sendable {
        public var title: String
        public var dueDate: Date?
        public var sendsToReminders: Bool

        public init(title: String, dueDate: Date?, sendsToReminders: Bool) {
            self.title = title
            self.dueDate = dueDate
            self.sendsToReminders = sendsToReminders
        }
    }

    /// The tasks found in this note's `lines`, less those already made from it.
    public func taskProposals(in lines: [NoteTaskExtractor.Line]) -> [NoteTaskExtractor.Proposal] {
        NoteTaskExtractor.proposals(in: lines, excluding: liveLinkedTasks.map(\.title))
    }

    /// Makes the reviewed tasks, each linked to this note and in its project. Blank titles make
    /// nothing.
    @discardableResult
    public func makeTasks(_ reviewed: [ReviewedTask], at date: Date = .now) -> [UserTask] {
        reviewed.compactMap { item in
            guard let task = makeTask(titled: item.title, at: date) else { return nil }
            task.setDueDate(item.dueDate, at: date)
            task.setSendsToReminders(item.sendsToReminders, at: date)
            return task
        }
    }
}
