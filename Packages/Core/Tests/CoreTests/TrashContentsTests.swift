import Foundation
import SwiftData
import Testing
@testable import Core

@MainActor
struct TrashContentsTests {

    private let earlier = Date(timeIntervalSince1970: 1_000)
    private let trashed = Date(timeIntervalSince1970: 2_000)

    /// A project is listed with what went with it; what went with it isn't listed again.
    @Test func aContainerListsWhatWentWithIt() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "House")
        context.insert(project)
        let folder = project.addFolder(named: "Kitchen")
        let filed = Note(title: "Plans"), loose = Note(title: "Budget"), alone = Note(title: "Old")
        let task = UserTask(title: "Call")
        [filed, loose, alone].forEach { context.insert($0) }
        context.insert(task)
        filed.assign(to: project)
        filed.file(in: folder)
        loose.assign(to: project)
        task.assign(to: project)
        alone.assign(to: project)
        alone.moveToTrash(at: earlier)

        project.moveToTrashWithContents(at: trashed)
        let contents = project.trashedContents
        #expect(contents.count == 4)                        // the folder, two notes, the task
        #expect(contents.filter { $0 === filed }.count == 1)
        #expect(!contents.contains { $0 === alone })
        #expect(filed.wentToTrashWithContainer && folder.wentToTrashWithContainer && task.wentToTrashWithContainer)
        #expect(!alone.wentToTrashWithContainer)
    }

    /// Put back on its own, a note doesn't return inside a folder or project no one can see.
    @Test func aNoteRestoredAloneLeavesItsTrashedFolderAndProject() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "House")
        context.insert(project)
        let folder = project.addFolder(named: "Kitchen")
        let note = Note(title: "Plans"), task = UserTask(title: "Call")
        context.insert(note)
        context.insert(task)
        note.assign(to: project)
        note.file(in: folder)
        task.file(in: folder)
        project.moveToTrashWithContents(at: trashed)

        TrashRestore.restore(note)
        TrashRestore.restore(task)
        #expect(!note.isInTrash && note.folder == nil && note.project == nil)
        #expect(!task.isInTrash && task.folder == nil)
        #expect(project.isInTrash && folder.isInTrash)

        TrashRestore.restore(folder)
        #expect(!folder.isInTrash && folder.project == nil)
    }

    @Test func deletingNowRemovesTheItemAndWhatWentWithIt() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let folder = Folder(name: "Kitchen"), sub = Folder(name: "Tiles", parent: folder)
        let inside = Note(title: "Grout"), separate = Note(title: "Old"), live = Note(title: "Keep")
        [folder, sub].forEach { context.insert($0) }
        [inside, separate, live].forEach { context.insert($0) }
        inside.file(in: sub)
        separate.moveToTrash(at: earlier)
        folder.moveToTrashWithContents(at: trashed)
        try context.save()

        // Removing the folder can take its subfolder with it (the subfolder relationship cascades),
        // depending on fetch order, so check what's left rather than the count.
        #expect(TrashPurge.deleteNow(folder, in: context).total >= 2)
        let left = try context.fetch(FetchDescriptor<Note>()).map(\.title).sorted()
        #expect(left == ["Keep", "Old"])
        #expect(try context.fetchCount(FetchDescriptor<Folder>()) == 0)
        // Something not in the Trash is never removed.
        #expect(TrashPurge.deleteNow(live, in: context).total == 0)
    }

    /// The sidebar's Trash badge counts the Trash's own rows: a project once (not what went
    /// with it), and Dev items and Constitutions too (journal #504).
    @Test func theTrashCountsItsOwnRows() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "House")
        context.insert(project)
        let filed = Note(title: "Plans"), alone = Note(title: "Old")
        [filed, alone].forEach { context.insert($0) }
        filed.assign(to: project)
        let decision = Decision(title: "Use tiles")
        let constitution = Constitution(name: "Old stack")
        context.insert(decision)
        context.insert(constitution)

        project.moveToTrashWithContents(at: trashed)
        alone.moveToTrash(at: earlier)
        decision.moveToTrash(at: trashed)
        constitution.moveToTrash(at: trashed)

        let notes = [filed, alone]
        #expect(TrashRows.own(notes).map(\.title) == ["Old"])
        let count = TrashRows.count(projects: [project], folders: [], notes: notes, tasks: [], captures: [],
                                    plans: [], issues: [], decisions: [decision], releases: [],
                                    constitutions: [constitution])
        #expect(count == 4)                                 // the project, the lone note, the decision, the Constitution
    }
}

