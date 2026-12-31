import Foundation
import SwiftData
import Testing
@testable import Core

struct SidebarDropTests {

    @Test func onlyFoldersProjectsTagsAndTrashTakeDrops() {
        let id = UUID()
        for section in [SidebarSection.folder(id), .project(id), .tag(id)] {
            #expect(SidebarDrop.accepts(.note(id), on: section))
            #expect(SidebarDrop.accepts(.task(id), on: section))
            #expect(!SidebarDrop.accepts(.capture(id), on: section))
            #expect(!SidebarDrop.accepts(.plan(id), on: section))
        }
        for target in [NavigationTarget.note(id), .task(id), .capture(id), .project(id), .folder(id)] {
            #expect(SidebarDrop.accepts(target, on: .trash))
        }
        #expect(!SidebarDrop.accepts(.plan(id), on: .trash))
        #expect(SidebarDrop.takesDrops(.trash) && SidebarDrop.takesDrops(.folder(id)))
        #expect(!SidebarDrop.takesDrops(.notes) && !SidebarDrop.takesDrops(.search))
        // Helix highlighted these and then refused the drop.
        for section in [SidebarSection.today, .notes, .allTasks, .capture, .devHome] {
            #expect(!SidebarDrop.accepts(.note(id), on: section))
            #expect(!SidebarDrop.accepts(.task(id), on: section))
        }
    }

    /// Helix's two folder rows disagreed about the item's project. NorthTrace: the item joins
    /// the folder's project, or leaves its project for a folder outside any.
    @Test func aFolderDropPutsTheItemInTheFoldersProject() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "App"), other = Project(title: "Other")
        [project, other].forEach(context.insert)
        let scoped = project.addFolder(named: "Specs")
        let loose = Folder(name: "Loose")
        context.insert(loose)
        let note = Note(title: "n")
        context.insert(note)
        note.assign(to: other)

        #expect(SidebarDrop.perform([.note(note.id)], on: .folder(scoped.id), in: context) == 1)
        #expect(note.folder === scoped && note.project === project)
        #expect(!(other.notes ?? []).contains { $0 === note })

        #expect(SidebarDrop.perform([.note(note.id)], on: .folder(loose.id), in: context) == 1)
        #expect(note.folder === loose && note.project == nil)

        // Already there: nothing changes.
        #expect(SidebarDrop.perform([.note(note.id)], on: .folder(loose.id), in: context) == 0)
    }

    @Test func aProjectDropLeavesAFolderOutsideThatProject() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "App")
        context.insert(project)
        let inProject = project.addFolder(named: "Specs")
        let loose = Folder(name: "Loose")
        context.insert(loose)
        let kept = UserTask(title: "kept"), moved = UserTask(title: "moved")
        [kept, moved].forEach(context.insert)
        kept.file(in: inProject)
        moved.file(in: loose)

        #expect(SidebarDrop.perform([.task(kept.id), .task(moved.id)], on: .project(project.id), in: context) == 2)
        #expect(kept.project === project && kept.folder === inProject)
        #expect(moved.project === project && moved.folder == nil)
        #expect(!(loose.tasks ?? []).contains { $0 === moved })
    }

    /// Helix took the item out of the Trash but left its trashed date set.
    @Test func droppingAnItemFromTheTrashOnAProjectRestoresIt() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "App")
        let task = UserTask(title: "t")
        context.insert(project)
        context.insert(task)
        task.moveToTrash()

        #expect(SidebarDrop.perform([.task(task.id)], on: .project(project.id), in: context) == 1)
        #expect(!task.isInTrash && task.deletedAt == nil)
    }

    @Test func aDestinationInTheTrashTakesNothing() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let folder = Folder(name: "Gone")
        let note = Note(title: "n")
        context.insert(folder)
        context.insert(note)
        folder.moveToTrash()

        #expect(SidebarDrop.perform([.note(note.id)], on: .folder(folder.id), in: context) == 0)
        #expect(note.folder == nil)
        #expect(SidebarDrop.perform([.note(note.id)], on: .folder(UUID()), in: context) == 0)
    }

    @Test func theTrashTakesAProjectWithItsContents() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "App")
        let note = Note(title: "n")
        context.insert(project)
        context.insert(note)
        note.assign(to: project)

        let date = Date(timeIntervalSince1970: 5_000)
        #expect(SidebarDrop.perform([.project(project.id), .note(note.id)], on: .trash, in: context, at: date) == 1)
        #expect(project.deletedAt == date && note.deletedAt == date)
    }

    @Test func aTagDropTagsOnce() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let tag = Core.Tag(name: "urgent")
        let note = Note(title: "n")
        context.insert(tag)
        context.insert(note)

        #expect(SidebarDrop.perform([.note(note.id)], on: .tag(tag.id), in: context) == 1)
        #expect(SidebarDrop.perform([.note(note.id)], on: .tag(tag.id), in: context) == 0)
        #expect(note.tags?.count == 1 && tag.notes?.count == 1)
    }

    @Test func aDropUndoesAsOneNamedStep() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let undo = UndoManager()
        context.undoManager = undo
        let folder = Folder(name: "F")
        let a = Note(title: "a"), b = Note(title: "b")
        context.insert(folder)
        [a, b].forEach(context.insert)
        try context.save()
        undo.removeAllActions()

        SidebarDrop.perform([.note(a.id), .note(b.id)], on: .folder(folder.id), in: context)
        context.processPendingChanges()
        #expect(undo.undoActionName == "Move to Folder")
        undo.undo()
        context.processPendingChanges()
        #expect(a.folder == nil && b.folder == nil)
        #expect(!undo.canUndo)
    }
}

struct SidebarBadgeTests {

    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    @Test func taskCountsSkipDoneAndTrashedTasks() {
        let dueLaterToday = UserTask(title: "later today", dueDate: now.addingTimeInterval(60))
        let overdue = UserTask(title: "late", dueDate: now.addingTimeInterval(-3 * 86_400))
        let flagged = UserTask(title: "flag")
        flagged.isFlagged = true
        let done = UserTask(title: "done", dueDate: now.addingTimeInterval(60))
        done.complete(at: now)
        let trashed = UserTask(title: "trashed", dueDate: now.addingTimeInterval(60))
        trashed.moveToTrash(at: now)

        let badges = TaskBadges(tasks: [dueLaterToday, overdue, flagged, done, trashed], now: now, calendar: calendar)
        #expect(badges == TaskBadges(today: 1, allTasks: 3, upcoming: 1, overdue: 1, flagged: 1))
        #expect(badges[.today] == 1)
        #expect(badges[.notes] == nil)
    }

    /// Helix's folder badge counted notes in the Trash too.
    @Test func containerCountsLeaveOutTheTrashAndDoneTasks() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let folder = Folder(name: "F")
        context.insert(folder)
        let live = Note(title: "live"), trashed = Note(title: "trashed")
        let open = UserTask(title: "open"), done = UserTask(title: "done")
        [live, trashed].forEach(context.insert)
        [open, done].forEach(context.insert)
        [live, trashed].forEach { $0.file(in: folder) }
        [open, done].forEach { $0.file(in: folder) }
        trashed.moveToTrash()
        done.complete()

        #expect(SidebarItemCount.of(folder) == 2)
    }
}

struct SidebarModelTests {

    @Test func blankNamesAreRefused() {
        let folder = Folder(name: "Specs")
        let project = Project(title: "App")
        #expect(!folder.rename(to: "   "))
        #expect(!project.rename(to: "\n"))
        #expect(folder.name == "Specs" && project.title == "App")
        #expect(folder.rename(to: "  Designs "))
        #expect(folder.name == "Designs")
    }

    /// Helix's "New Subfolder…" kept project trees in their project; the rule moved to the model.
    @Test func aSubfolderStaysInItsProject() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "App")
        context.insert(project)
        let top = project.addFolder(named: "Specs")
        let sub = top.addSubfolder(named: "UI")
        #expect(sub.parent === top && sub.project === project)
        #expect(top.sortedChildren.first === sub)
        #expect(sub.modelContext != nil)
    }

    @Test func reorderingTouchesOnlyMovedProjects() {
        let a = Project(title: "A"), b = Project(title: "B"), c = Project(title: "C")
        Project.applyOrder([a, b, c])
        let stamp = Date(timeIntervalSince1970: 1)
        [a, b, c].forEach { $0.updatedAt = stamp }

        Project.applyOrder([a, c, b])
        #expect([a.sortOrder, c.sortOrder, b.sortOrder] == [Int]([0, 1, 2]))
        #expect(a.updatedAt == stamp)
        #expect(b.updatedAt != stamp && c.updatedAt != stamp)
    }

    @Test func archivingKeepsTheProjectOutOfTheTrash() {
        let project = Project(title: "Old")
        project.setArchived(true)
        #expect(project.isArchived && !project.isInTrash)
    }
}
