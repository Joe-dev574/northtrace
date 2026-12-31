//
//  Folder+Trash.swift
//  Core
//
//  A folder goes to the Trash with what's in it (Phase 6, file 79, reworking Helix 1's
//  TrashManager.swift; the rule of decision 9CE7EC8C, which projects follow since Phase 2).
//  Changes from Helix:
//  - Moving a folder to the Trash moves its live notes, tasks and subfolders with it, all with
//    the same `deletedAt`; Restore brings back only what went with it. Helix had no folder
//    Trash: deleting a folder unfiled its notes (and purged its subfolders) at once.
//  - The walk down the tree stops at a folder it has already seen, because sync can merge a
//    loop made on two devices.
//  - A folder restored while the folder above it (or its project) is still in the Trash moves
//    to the top level (out of the project), so it never comes back somewhere no one can see.
//

import Foundation

extension Folder {

    /// Moves the folder to the Trash, with every subfolder, note and task in it that isn't
    /// already there, all under one timestamp.
    public func moveToTrashWithContents(at date: Date = .now) {
        var seen: Set<ObjectIdentifier> = []
        trashTree(at: date, seen: &seen)
    }

    /// Restores the folder and only what went to the Trash with it.
    public func restoreFromTrash(at date: Date = .now) {
        guard let trashedAt = deletedAt else { return }
        if let parent, parent.isInTrash { move(to: nil) }
        if let project, project.isInTrash { assign(to: nil) }
        var seen: Set<ObjectIdentifier> = []
        restoreTree(trashedAt: trashedAt, at: date, seen: &seen)
    }

    /// Trashes this folder and what's live in it (also used by `Project.moveToTrashWithContents`).
    func trashTree(at date: Date, seen: inout Set<ObjectIdentifier>) {
        guard seen.insert(ObjectIdentifier(self)).inserted else { return }
        for child in children ?? [] where !child.isInTrash { child.trashTree(at: date, seen: &seen) }
        for note in notes ?? [] where !note.isInTrash { note.moveToTrash(at: date) }
        for task in tasks ?? [] where !task.isInTrash { task.moveToTrash(at: date) }
        moveToTrash(at: date)
    }

    /// Restores this folder and what went with it (also used by `Project.restoreFromTrash`).
    func restoreTree(trashedAt: Date, at date: Date, seen: inout Set<ObjectIdentifier>) {
        guard seen.insert(ObjectIdentifier(self)).inserted, deletedAt == trashedAt else { return }
        for child in children ?? [] where child.deletedAt == trashedAt {
            child.restoreTree(trashedAt: trashedAt, at: date, seen: &seen)
        }
        for note in notes ?? [] where note.deletedAt == trashedAt { note.restore(at: date) }
        for task in tasks ?? [] where task.deletedAt == trashedAt { task.restore(at: date) }
        restore(at: date)
    }
}
