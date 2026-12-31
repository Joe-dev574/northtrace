//
//  TrashContents.swift
//  Core
//
//  The rules behind the Trash screen (Phase 6, file 80), taken out of Helix 1's
//  Models/TrashView.swift so they're tested without a screen: what the Trash lists, putting
//  one item back, and removing one item now. Changes from Helix:
//  - A project or folder is listed once, with what went to the Trash with it
//    (`trashedContents`); those items aren't listed again on their own. Helix listed only
//    notes and tasks, in a flat list, and had no project or folder Trash.
//  - Restoring one note or task out of a folder or project that's still in the Trash takes it
//    out of that folder or project, so it never comes back somewhere no one can see. Helix
//    cleared its trash flag only.
//  - Removing one item now (`TrashPurge.deleteNow`) also removes what went to the Trash with
//    it, and clears the undo history like Empty Trash. Helix rebuilt deleted notes from a
//    snapshot to undo, which lost their tags, pictures and links.
//

import Foundation
import SwiftData

// MARK: - What went with a container

extension Note {
    /// `true` when the note went to the Trash with its folder or project, so it's listed there.
    public var wentToTrashWithContainer: Bool {
        guard let deletedAt else { return false }
        return folder?.deletedAt == deletedAt || project?.deletedAt == deletedAt
    }

    /// Puts the note back. Out of a folder or project still in the Trash, it comes back unfiled.
    public func restoreFromTrash(at date: Date = .now) {
        guard isInTrash else { return }
        if folder?.isInTrash == true { file(in: nil) }
        if project?.isInTrash == true { assign(to: nil) }
        restore(at: date)
    }
}

extension UserTask {
    /// `true` when the task went to the Trash with its folder or project, so it's listed there.
    public var wentToTrashWithContainer: Bool {
        guard let deletedAt else { return false }
        return folder?.deletedAt == deletedAt || project?.deletedAt == deletedAt
    }

    /// Puts the task back. Out of a folder or project still in the Trash, it comes back unfiled.
    public func restoreFromTrash(at date: Date = .now) {
        guard isInTrash else { return }
        if folder?.isInTrash == true { file(in: nil) }
        if project?.isInTrash == true { assign(to: nil) }
        restore(at: date)
    }
}

extension Folder {
    /// `true` when the folder went to the Trash with the folder above it or its project.
    public var wentToTrashWithContainer: Bool {
        guard let deletedAt else { return false }
        return parent?.deletedAt == deletedAt || project?.deletedAt == deletedAt
    }

    /// What went to the Trash with this folder: its subfolders, notes and tasks with the same
    /// `deletedAt`, at any depth. Stops at a folder already seen (sync loops).
    public var trashedContents: [any SyncedRecord] {
        guard let deletedAt else { return [] }
        var seen: Set<ObjectIdentifier> = [ObjectIdentifier(self)]
        return contents(trashedAt: deletedAt, seen: &seen)
    }

    func contents(trashedAt: Date, seen: inout Set<ObjectIdentifier>) -> [any SyncedRecord] {
        var found: [any SyncedRecord] = []
        found += (notes ?? []).filter { $0.deletedAt == trashedAt } as [any SyncedRecord]
        found += (tasks ?? []).filter { $0.deletedAt == trashedAt } as [any SyncedRecord]
        for child in children ?? [] where child.deletedAt == trashedAt && seen.insert(ObjectIdentifier(child)).inserted {
            found.append(child)
            found += child.contents(trashedAt: trashedAt, seen: &seen)
        }
        return found
    }
}

extension Project {
    /// What went to the Trash with this project: its folders (and what's in them), tasks and
    /// notes with the same `deletedAt`.
    public var trashedContents: [any SyncedRecord] {
        guard let deletedAt else { return [] }
        var seen: Set<ObjectIdentifier> = []
        var found: [any SyncedRecord] = []
        for folder in folders ?? [] where folder.deletedAt == deletedAt && seen.insert(ObjectIdentifier(folder)).inserted {
            found.append(folder)
            found += folder.contents(trashedAt: deletedAt, seen: &seen)
        }
        // A note or task filed in one of those folders was found there already.
        let inFolders = Set(found.map { ObjectIdentifier($0) })
        found += (tasks ?? []).filter { $0.deletedAt == deletedAt && !inFolders.contains(ObjectIdentifier($0)) } as [any SyncedRecord]
        found += (notes ?? []).filter { $0.deletedAt == deletedAt && !inFolders.contains(ObjectIdentifier($0)) } as [any SyncedRecord]
        return found
    }
}

// MARK: - Putting one item back

public enum TrashRestore {
    /// Puts `record` back, with whatever went to the Trash with it (projects, folders and, since
    /// file 96, build plans).
    public static func restore(_ record: any SyncedRecord, at date: Date = .now) {
        switch record {
        case let project as Project: project.restoreFromTrash(at: date)
        case let folder as Folder: folder.restoreFromTrash(at: date)
        case let note as Note: note.restoreFromTrash(at: date)
        case let task as UserTask: task.restoreFromTrash(at: date)
        case let plan as BuildPlan: plan.restoreFromTrash(at: date)
        default: record.restore(at: date)
        }
    }
}

// MARK: - The Trash's own rows

/// Which trashed items the Trash lists as rows of their own (Phase 11, journal #504): every
/// live item in the Trash, except notes, tasks and folders that went with their folder or
/// project, which are listed inside it. The Trash screen builds its sections from these, and
/// the sidebar's Trash badge counts them, so the two always agree. Helix's badge counted notes
/// and tasks only; NorthTrace's first badge left out Dev items and Constitutions.
public nonisolated enum TrashRows {

    /// Live items, for kinds that are always listed on their own (projects, captures, Dev
    /// items, Constitutions). `isLive` first: Empty Trash removes rows a query still holds.
    public static func own<Item: PersistentModel>(_ items: [Item]) -> [Item] {
        items.filter(\.isLive)
    }

    public static func own(_ folders: [Folder]) -> [Folder] {
        folders.filter { $0.isLive && !$0.wentToTrashWithContainer }
    }

    public static func own(_ notes: [Note]) -> [Note] {
        notes.filter { $0.isLive && !$0.wentToTrashWithContainer }
    }

    public static func own(_ tasks: [UserTask]) -> [UserTask] {
        tasks.filter { $0.isLive && !$0.wentToTrashWithContainer }
    }

    /// How many rows the Trash shows.
    public static func count(projects: [Project], folders: [Folder], notes: [Note], tasks: [UserTask],
                             captures: [Capture], plans: [BuildPlan], issues: [IssueLog],
                             decisions: [Decision], releases: [Release], constitutions: [Constitution]) -> Int {
        own(projects).count + own(folders).count + own(notes).count + own(tasks).count
            + own(captures).count + own(plans).count + own(issues).count + own(decisions).count
            + own(releases).count + own(constitutions).count
    }
}
