//
//  Folder.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 11). Changes from Helix:
//  - The shared SyncedRecord fields, including `updatedAt` (Helix's Folder had none, so
//    duplicate repair picked the oldest-created copy instead of the latest edit).
//  - `childrenOrNil` (written for OutlineGroup, which Helix no longer used) becomes
//    `sortedChildren`; soft-deleted children are left out.
//  - Moving a folder sets both sides of the relationship.
//  - `notes`, `tasks` and `project` arrived with Note, UserTask and Project (files 14–16).
//

import Design
import Foundation
import SwiftData

/// A folder that groups notes (and tasks), nestable to any depth.
@Model
public nonisolated final class Folder: SyncedRecord {
    public var id: UUID = UUID()
    /// Name shown in the sidebar.
    public var name: String = ""
    /// Position among its siblings when shown in manual order.
    public var sortOrder: Int = 0
    /// Hidden from the main sidebar but kept.
    public var isArchived: Bool = false
    /// `#RRGGBB` icon colour, or `nil` for the default.
    public private(set) var colorHex: String?
    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now
    public var deletedAt: Date?

    /// The folder one level up, or `nil` for a top-level folder.
    public internal(set) var parent: Folder?
    /// The project this folder is scoped to, if any. Purging the project leaves it unscoped.
    public private(set) var project: Project?
    /// Subfolders; purging a folder purges its subfolders.
    @Relationship(deleteRule: .cascade, inverse: \Folder.parent)
    public private(set) var children: [Folder]? = []
    /// Notes filed here; purging the folder leaves them unfiled. Set through `Note.file(in:)`.
    @Relationship(deleteRule: .nullify, inverse: \Note.folder)
    public internal(set) var notes: [Note]? = []
    /// Tasks filed here; purging the folder leaves them unfiled. Set through `UserTask.file(in:)`.
    @Relationship(deleteRule: .nullify, inverse: \UserTask.folder)
    public internal(set) var tasks: [UserTask]? = []

    public init(name: String, parent: Folder? = nil) {
        self.name = name
        if let parent { move(to: parent) }
    }

    /// Live subfolders, by name.
    public var sortedChildren: [Folder] {
        (children ?? [])
            .filter { !$0.isInTrash }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Moves the folder under `newParent` (or to the top level with `nil`), updating both
    /// sides. Returns `false`, and changes nothing, if that would put a folder inside itself.
    @discardableResult
    public func move(to newParent: Folder?) -> Bool {
        if let newParent, newParent === self || newParent.isDescendant(of: self) {
            return false
        }
        parent?.children?.removeAll { $0 === self }
        parent = newParent
        if let newParent {
            newParent.children.append(self)
        }
        touch()
        return true
    }

    /// Scopes the folder to `newProject`, or to no project with `nil`.
    public func assign(to newProject: Project?) {
        project?.folders?.removeAll { $0 === self }
        project = newProject
        if let newProject, !(newProject.folders ?? []).contains(where: { $0 === self }) {
            newProject.folders.append(self)
        }
        touch()
    }

    /// Makes a subfolder called `name` here, in this folder's project, so a project's folder
    /// tree stays in the project as it grows deeper.
    @discardableResult
    public func addSubfolder(named name: String) -> Folder {
        let child = Folder(name: name)
        modelContext?.insert(child)
        child.move(to: self)
        child.assign(to: project)
        return child
    }

    /// Renames the folder. A blank name is refused (returns `false`) and changes nothing.
    @discardableResult
    public func rename(to newName: String) -> Bool {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if trimmed != name {
            name = trimmed
            touch()
        }
        return true
    }

    /// `true` if `ancestor` is somewhere above this folder. Stops if sync has made a loop.
    public func isDescendant(of ancestor: Folder) -> Bool {
        var seen: Set<ObjectIdentifier> = []
        var current = parent
        while let folder = current, seen.insert(ObjectIdentifier(folder)).inserted {
            if folder === ancestor { return true }
            current = folder.parent
        }
        return false
    }

    /// Sets the icon colour. Invalid hex is ignored (returns `false`) rather than stored.
    @discardableResult
    public func setColor(hex: String?) -> Bool {
        guard let hex else {
            colorHex = nil
            touch()
            return true
        }
        guard let valid = HexColor(hex) else { return false }
        colorHex = valid.string
        touch()
        return true
    }
}
