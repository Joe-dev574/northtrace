//
//  Note+Inspector.swift
//  Core
//
//  The rules behind the note inspector (Phase 5, file 66), taken out of Helix 1's
//  NoteInspectorView.swift so they're tested without a screen. Changes from Helix:
//  - Changing the type is `Note.changeType(to:)` (Note.swift, which owns the body).
//  - The folder picker offers the folders of the note's project, or the folders outside any
//    project when it has none. Helix offered folders only for notes in a project, so a note
//    outside one couldn't be filed from the inspector.
//  - Linked tasks and plans come from the note's own relationships, without the Trash; Helix
//    filtered every task in the store on each redraw to find the note's.
//

import Foundation

extension Note {

    // MARK: - Linked items

    /// Tasks linked to this note, without the Trash: open ones first, then by due date (tasks
    /// with none last), then by title.
    public var liveLinkedTasks: [UserTask] {
        (linkedTasks ?? []).filter { !$0.isInTrash }.sorted { lhs, rhs in
            if lhs.isCompleted != rhs.isCompleted { return !lhs.isCompleted }
            switch (lhs.dueDate, rhs.dueDate) {
            case let (l?, r?) where l != r: return l < r
            case (.some, nil): return true
            case (nil, .some): return false
            default: return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
        }
    }

    /// Build plans this note is attached to, without the Trash, most recently edited first.
    public var liveLinkedPlans: [BuildPlan] {
        (linkedPlans ?? []).filter { !$0.isInTrash }.sorted { $0.updatedAt > $1.updatedAt }
    }
}

extension Folder {

    /// The folders a note in `project` can be filed in: live, unarchived folders of that
    /// project (or outside any project, for `nil`), by path. The note's `current` folder is
    /// kept in the list even when it doesn't qualify, so the picker always shows its value.
    public static func choices(forNoteIn project: Project?, current: Folder?, among folders: [Folder]) -> [Folder] {
        var choices = folders.filter { folder in
            !folder.isInTrash && !folder.isArchived && folder.project === project
        }
        if let current, !choices.contains(where: { $0 === current }) {
            choices.append(current)
        }
        return choices.sorted { $0.pathName.localizedStandardCompare($1.pathName) == .orderedAscending }
    }

    /// The folder's name after its parents' ("Work › Clients › Acme"), for pickers that list
    /// nested folders in one menu. Stops if sync has made a loop.
    public var pathName: String {
        var names = [name]
        var seen: Set<ObjectIdentifier> = [ObjectIdentifier(self)]
        var current = parent
        while let folder = current, seen.insert(ObjectIdentifier(folder)).inserted {
            names.insert(folder.name, at: 0)
            current = folder.parent
        }
        return names.joined(separator: " › ")
    }
}
