import Foundation
import SwiftData
import Testing
@testable import Core

struct ProjectTests {

    /// Helix's Restore brought back every trashed task in the project. NorthTrace brings back
    /// only what went to the Trash with the project.
    @Test func restoreBringsBackOnlyWhatWentWithTheProject() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "App")
        let keep = UserTask(title: "live task")
        let deletedEarlier = UserTask(title: "deleted on purpose")
        let note = Note(title: "live note")
        context.insert(project)
        [keep, deletedEarlier].forEach(context.insert)
        context.insert(note)
        keep.assign(to: project)
        deletedEarlier.assign(to: project)
        note.assign(to: project)

        deletedEarlier.moveToTrash(at: Date(timeIntervalSince1970: 1_000))
        project.moveToTrashWithContents(at: Date(timeIntervalSince1970: 2_000))
        #expect(project.isInTrash && keep.isInTrash && note.isInTrash)

        project.restoreFromTrash(at: Date(timeIntervalSince1970: 3_000))
        #expect(!project.isInTrash && !keep.isInTrash && !note.isInTrash)
        #expect(deletedEarlier.isInTrash)
    }

    /// Helix trashed a project by archiving it; Restore then un-archived it.
    @Test func trashAndArchiveAreSeparate() {
        let project = Project(title: "Old")
        project.isArchived = true
        project.moveToTrashWithContents()
        project.restoreFromTrash()
        #expect(project.isArchived)
        #expect(!project.isInTrash)
    }

    @Test func assigningSetsBothSidesAndMovesCleanly() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let alpha = Project(title: "Alpha")
        let beta = Project(title: "Beta")
        let task = UserTask(title: "t")
        let note = Note(title: "n")
        let folder = Folder(name: "f")
        [alpha, beta].forEach(context.insert)
        context.insert(task)
        context.insert(note)
        context.insert(folder)

        task.assign(to: alpha)
        note.assign(to: alpha)
        folder.assign(to: alpha)
        #expect(alpha.tasks?.count == 1 && alpha.notes?.count == 1 && alpha.folders?.count == 1)

        task.assign(to: beta)
        note.assign(to: nil)
        try context.save()
        #expect(alpha.tasks?.isEmpty == true && beta.tasks?.count == 1)
        #expect(alpha.notes?.isEmpty == true && note.project == nil)
    }

    /// Purging a project unlinks everything in it; nothing else is purged with it.
    @Test func purgingAProjectKeepsItsItems() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "Gone")
        let task = UserTask(title: "t")
        let note = Note(title: "n")
        let folder = Folder(name: "f")
        context.insert(project)
        context.insert(task)
        context.insert(note)
        context.insert(folder)
        task.assign(to: project)
        note.assign(to: project)
        folder.assign(to: project)
        try context.save()

        context.delete(project)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<UserTask>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<Note>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<Folder>()) == 1)
        #expect(task.project == nil && note.project == nil && folder.project == nil)
    }

    @Test func dashboardCountsSkipTheTrashAndUseTheGivenDate() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let now = Date(timeIntervalSince1970: 1_000_000)
        let project = Project(title: "App")
        context.insert(project)
        let overdue = UserTask(title: "late", dueDate: now.addingTimeInterval(-3600))
        let done = UserTask(title: "done")
        let trashed = UserTask(title: "trashed")
        for task in [overdue, done, trashed] {
            context.insert(task)
            task.assign(to: project)
        }
        done.complete(at: now)
        trashed.moveToTrash(at: now)

        #expect(project.progress == 0.5)
        #expect(project.openTaskCount == 1)
        #expect(project.taskCount == 2 && project.completedTaskCount == 1)
        #expect(project.overdueTaskCount(now: now) == 1)
        #expect(Project(title: "empty").progress == 0)
    }

    @Test func targetOverdueOnlyWhileActive() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let project = Project(title: "App", targetDate: now.addingTimeInterval(-60))
        #expect(project.isTargetOverdue(now: now))
        project.isArchived = true
        #expect(!project.isTargetOverdue(now: now))
    }

    @Test func colourIsStoredStrictly() {
        let project = Project(title: "App")
        #expect(project.setColor(hex: "#10b981"))
        #expect(project.colorHex == "#10B981")
        #expect(project.setColor(hex: "green") == false)
        #expect(project.colorHex == "#10B981")
    }
}
