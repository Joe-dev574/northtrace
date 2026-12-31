//
//  Project.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 16). Changes from Helix:
//  - Trash and Archive are separate. Helix "trashed" a project by archiving it, so the two
//    looked the same, and Restore un-archived projects that had been archived on purpose.
//  - Moving a project to the Trash takes its live tasks, notes and folders (with what's in
//    them, since file 79) with it, stamped with the same time, and Restore brings back only those. Helix's Restore brought back every trashed
//    task and note in the project, including ones deleted on purpose earlier.
//  - Every relationship to a project unlinks (nullify). Helix deleted a project's tasks and
//    folders but only unlinked its notes; in NorthTrace, purging trashed items is the
//    soft-delete purge's job, item by item.
//  - Dashboard counts take the date, so they're testable.
//  - Dropped the unused SwiftUI import and a no-op `@Attribute`; `projectTitle` → `title`.
//  - `buildPlans` arrived with BuildPlan (file 23), `issues` with IssueLog (file 26) and
//    `releases` with Release (file 27).
//

import Design
import Foundation
import SwiftData

/// A project: groups tasks, notes and folders, plus its build plans, issues and releases.
@Model
public nonisolated final class Project: SyncedRecord {
    public var id: UUID = UUID()
    public var title: String = ""
    /// One line shown under the title.
    public var subtitle: String?
    /// Current phase or milestone label, for example "Alpha" or "v1.2".
    public var phase: String?
    /// Deadline shown in the project header.
    public var targetDate: Date?
    /// Hidden from the active sidebar list, but not in the Trash.
    public var isArchived: Bool = false
    /// `#RRGGBB` icon colour, or `nil` for the default.
    public private(set) var colorHex: String?
    /// Position in the sidebar when sorted by hand.
    public var sortOrder: Int = 0
    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now
    public var deletedAt: Date?

    @Relationship(deleteRule: .nullify, inverse: \UserTask.project)
    public internal(set) var tasks: [UserTask]? = []
    @Relationship(deleteRule: .nullify, inverse: \Note.project)
    public internal(set) var notes: [Note]? = []
    @Relationship(deleteRule: .nullify, inverse: \Folder.project)
    public internal(set) var folders: [Folder]? = []
    /// Set through `BuildPlan.assign(to:)`. Plans are durable records: purging a project only unlinks them.
    public internal(set) var buildPlans: [BuildPlan]? = []
    /// Set through `IssueLog.assign(to:)`. Issues are records too: purging a project only unlinks them.
    public internal(set) var issues: [IssueLog]? = []
    /// Set through `Release.assign(to:)`. Releases are records too: purging a project only unlinks them.
    public internal(set) var releases: [Release]? = []

    public init(title: String, subtitle: String? = nil, phase: String? = nil, targetDate: Date? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.phase = phase
        self.targetDate = targetDate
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

    /// Renames the project. A blank name is refused (returns `false`) and changes nothing.
    @discardableResult
    public func rename(to newTitle: String) -> Bool {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if trimmed != title {
            title = trimmed
            touch()
        }
        return true
    }

    /// Archives the project (hidden from the sidebar but kept), or brings it back.
    public func setArchived(_ archived: Bool) {
        guard archived != isArchived else { return }
        isArchived = archived
        touch()
    }

    /// Makes a top-level folder called `name` in this project.
    @discardableResult
    public func addFolder(named name: String) -> Folder {
        let folder = Folder(name: name)
        modelContext?.insert(folder)
        folder.assign(to: self)
        return folder
    }

    /// Numbers `projects` in the order given (the sidebar's drag to reorder). Only projects
    /// whose position changed are touched, so a reorder doesn't win every sync conflict.
    public static func applyOrder(_ projects: [Project]) {
        for (index, project) in projects.enumerated() where project.sortOrder != index {
            project.sortOrder = index
            project.touch()
        }
    }

    // MARK: - Trash (the project and what was live in it)

    /// Moves the project to the Trash, with every folder, task and note in it that isn't
    /// already there (and what's in those folders). They share one timestamp, so
    /// `restoreFromTrash()` can tell them apart from items that were deleted on their own earlier.
    public func moveToTrashWithContents(at date: Date = .now) {
        var seen: Set<ObjectIdentifier> = []
        for folder in folders ?? [] where !folder.isInTrash { folder.trashTree(at: date, seen: &seen) }
        for task in tasks ?? [] where !task.isInTrash { task.moveToTrash(at: date) }
        for note in notes ?? [] where !note.isInTrash { note.moveToTrash(at: date) }
        moveToTrash(at: date)
    }

    /// Restores the project and only the folders, tasks and notes that went to the Trash with it.
    public func restoreFromTrash(at date: Date = .now) {
        guard let trashedAt = deletedAt else { return }
        var seen: Set<ObjectIdentifier> = []
        for folder in folders ?? [] where folder.deletedAt == trashedAt {
            folder.restoreTree(trashedAt: trashedAt, at: date, seen: &seen)
        }
        for task in tasks ?? [] where task.deletedAt == trashedAt { task.restore(at: date) }
        for note in notes ?? [] where note.deletedAt == trashedAt { note.restore(at: date) }
        restore(at: date)
    }

    // MARK: - Dashboard counts (live items only)

    private var liveTasks: [UserTask] { (tasks ?? []).filter { !$0.isInTrash } }

    /// Share of live tasks completed, 0–1. Zero for a project with no tasks.
    public var progress: Double {
        let live = liveTasks
        guard !live.isEmpty else { return 0 }
        return Double(live.filter(\.isCompleted).count) / Double(live.count)
    }

    public var openTaskCount: Int { liveTasks.filter { !$0.isCompleted }.count }

    /// Live tasks in the project, done or not (the header's "3 of 8 tasks done").
    public var taskCount: Int { liveTasks.count }

    public var completedTaskCount: Int { liveTasks.filter(\.isCompleted).count }

    public func overdueTaskCount(now: Date = .now) -> Int {
        liveTasks.filter { $0.isOverdue(now: now) }.count
    }

    public func upcomingTaskCount(now: Date = .now, calendar: Calendar = .current) -> Int {
        liveTasks.filter { $0.isUpcoming(now: now, calendar: calendar) }.count
    }

    public var noteCount: Int { (notes ?? []).filter { !$0.isInTrash }.count }

    /// `true` when the target date has passed and the project is still active.
    public func isTargetOverdue(now: Date = .now) -> Bool {
        guard let targetDate, !isArchived, !isInTrash else { return false }
        return targetDate < now
    }
}
