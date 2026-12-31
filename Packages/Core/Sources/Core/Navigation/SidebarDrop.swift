//
//  SidebarDrop.swift
//  Core
//
//  Ported from the drop handlers in Helix 1's sidebar (Phase 4, files 47–52: SidebarItemRow,
//  TrashSidebarRow, SidebarProjectRow, SidebarFolderRow, FolderTreeView's FolderDropRow and
//  SidebarContentDrop). What happens when something is dropped on a sidebar row: one rule,
//  tested, used by every row. Changes from Helix:
//  - One rule instead of a hand-written move in each row. Helix's rows disagreed: dropping on
//    a folder in the tree kept the item's project, the same drop on `SidebarFolderRow` cleared
//    it; the project and folder rows took items out of the Trash but left `trashedAt` set.
//  - Moves go through the models' own functions (`file(in:)`, `assign(to:)`, `addTag`,
//    `moveToTrash`, `moveToTrashWithContents`), which set both sides and touch the item.
//  - An item's folder and project never disagree: a drop on a folder puts the item in that
//    folder's project (or none), and a drop on a project takes it out of a folder that isn't
//    in that project.
//  - Each drop is one named undo step.
//  - Rows that take no drops don't offer to. Helix highlighted Today, Notes and All Tasks as
//    drop targets and then refused every drop on them.
//  - Dropping a task on Capture is gone: Capture is its own model now (what the phone sends
//    in), so nothing is sorted back into it.
//

import Foundation
import SwiftData

/// Notes and tasks: what the sidebar files, assigns and tags.
nonisolated protocol SidebarMovable: SyncedRecord {
    var folder: Folder? { get }
    var project: Project? { get }
    var tags: [Tag]? { get }
    func file(in newFolder: Folder?)
    func assign(to newProject: Project?)
    func addTag(_ tag: Tag)
}

extension Note: SidebarMovable {}
extension UserTask: SidebarMovable {}

public nonisolated enum SidebarDrop {

    /// Whether `section`'s row takes any drop at all (so other rows don't offer to).
    public static func takesDrops(_ section: SidebarSection) -> Bool {
        switch section {
        case .folder, .project, .tag, .trash: true
        default: false
        }
    }

    /// Whether `section`'s row takes `target`. Folders, projects and tags take notes and tasks;
    /// the Trash also takes captures, projects and folders; other rows take nothing.
    public static func accepts(_ target: NavigationTarget, on section: SidebarSection) -> Bool {
        switch (section, target) {
        case (.folder, .note), (.folder, .task),
             (.project, .note), (.project, .task),
             (.tag, .note), (.tag, .task):
            true
        case (.trash, .note), (.trash, .task), (.trash, .capture), (.trash, .project), (.trash, .folder):
            true
        default:
            false
        }
    }

    /// Drops `targets` on `section`'s row as one undo step on the context's undo history.
    /// Returns how many items changed; items the row doesn't take, items already there, and a
    /// destination that's gone or in the Trash change nothing.
    @MainActor @discardableResult
    public static func perform(
        _ targets: [NavigationTarget], on section: SidebarSection, in context: ModelContext, at date: Date = .now
    ) -> Int {
        let accepted = targets.filter { accepts($0, on: section) }
        guard !accepted.isEmpty, let destination = Destination(section, in: context) else { return 0 }
        return UndoStep.perform(destination.actionName, undoManager: context.undoManager) {
            accepted.reduce(0) { moved, target in
                guard let record = target.record(in: context) else { return moved }
                return destination.take(record, at: date) ? moved + 1 : moved
            }
        }
    }

    // MARK: - Destinations

    private enum Destination {
        case folder(Folder)
        case project(Project)
        case tag(Tag)
        case trash

        /// The row's live destination; nil for rows that take no drops, and for a folder,
        /// project or tag that's gone or in the Trash.
        @MainActor
        init?(_ section: SidebarSection, in context: ModelContext) {
            switch section {
            case .folder(let id):
                guard let folder = Self.live(FetchDescriptor<Folder>(predicate: #Predicate { $0.id == id }), in: context)
                else { return nil }
                self = .folder(folder)
            case .project(let id):
                guard let project = Self.live(FetchDescriptor<Project>(predicate: #Predicate { $0.id == id }), in: context)
                else { return nil }
                self = .project(project)
            case .tag(let id):
                guard let tag = Self.live(FetchDescriptor<Tag>(predicate: #Predicate { $0.id == id }), in: context)
                else { return nil }
                self = .tag(tag)
            case .trash:
                self = .trash
            default:
                return nil
            }
        }

        @MainActor
        private static func live<T: PersistentModel & SyncedRecord>(_ descriptor: FetchDescriptor<T>, in context: ModelContext) -> T? {
            var descriptor = descriptor
            descriptor.fetchLimit = 1
            guard let record = (try? context.fetch(descriptor))?.first, !record.isInTrash else { return nil }
            return record
        }

        var actionName: String {
            switch self {
            case .folder: String(localized: "Move to Folder", bundle: .module)
            case .project: String(localized: "Move to Project", bundle: .module)
            case .tag: String(localized: "Add Tag", bundle: .module)
            case .trash: String(localized: "Move to Trash", bundle: .module)
            }
        }

        /// Moves one item here; `false` when nothing changed.
        func take(_ record: any SyncedRecord, at date: Date) -> Bool {
            switch self {
            case .trash:
                guard !record.isInTrash else { return false }
                if let project = record as? Project {
                    project.moveToTrashWithContents(at: date)
                } else if let folder = record as? Folder {
                    folder.moveToTrashWithContents(at: date)
                } else {
                    record.moveToTrash(at: date)
                }
                return true

            case .folder(let folder):
                guard let item = record as? any SidebarMovable else { return false }
                if item.folder === folder, item.project === folder.project, !item.isInTrash { return false }
                // Dragged out of the Trash list: the drop puts it back as well as moving it.
                if item.isInTrash { item.restore(at: date) }
                item.file(in: folder)
                item.assign(to: folder.project)
                return true

            case .project(let project):
                guard let item = record as? any SidebarMovable else { return false }
                if item.project === project, !item.isInTrash { return false }
                if item.isInTrash { item.restore(at: date) }
                if let folder = item.folder, folder.project !== project { item.file(in: nil) }
                item.assign(to: project)
                return true

            case .tag(let tag):
                guard let item = record as? any SidebarMovable,
                      !(item.tags ?? []).contains(where: { $0 === tag })
                else { return false }
                item.addTag(tag)
                return true
            }
        }
    }
}
