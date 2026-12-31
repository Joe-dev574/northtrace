import Foundation
import SwiftData
import Testing
@testable import Core

@MainActor
struct FolderTrashTests {

    private let earlier = Date(timeIntervalSince1970: 1_000)
    private let trashed = Date(timeIntervalSince1970: 2_000)
    private let restored = Date(timeIntervalSince1970: 3_000)

    /// The folder, its subfolders and what's filed in them go together, and only those come back.
    @Test func aFolderGoesToTheTrashWithItsContentsAndOnlyThoseReturn() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let folder = Folder(name: "Kitchen")
        let sub = Folder(name: "Tiles", parent: folder)
        let note = Note(title: "Plans"), deep = Note(title: "Grout"), gone = Note(title: "Old")
        let task = UserTask(title: "Order tiles")
        [folder, sub].forEach { context.insert($0) }
        [note, deep, gone].forEach { context.insert($0) }
        context.insert(task)
        note.file(in: folder)
        gone.file(in: folder)
        deep.file(in: sub)
        task.file(in: sub)
        gone.moveToTrash(at: earlier)

        folder.moveToTrashWithContents(at: trashed)
        #expect([folder, sub].allSatisfy { $0.deletedAt == trashed })
        #expect([note, deep].allSatisfy { $0.deletedAt == trashed })
        #expect(task.deletedAt == trashed)
        #expect(gone.deletedAt == earlier)

        folder.restoreFromTrash(at: restored)
        #expect(![folder, sub].contains { $0.isInTrash })
        #expect(![note, deep].contains { $0.isInTrash } && !task.isInTrash)
        #expect(gone.isInTrash)                             // deleted on its own, so it stays
    }

    /// Sync can merge a loop made on two devices; the walk still ends.
    @Test func aLoopFromSyncDoesNotTrapTheWalk() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let a = Folder(name: "A"), b = Folder(name: "B", parent: a)
        context.insert(a)
        context.insert(b)
        a.parent = b                                        // what a bad merge could leave
        b.moveToTrashWithContents(at: trashed)
        #expect(a.isInTrash && b.isInTrash)
        b.restoreFromTrash(at: restored)
        #expect(!a.isInTrash)
    }

    /// Restored on its own, a subfolder doesn't come back inside a folder that's in the Trash.
    @Test func aSubfolderRestoredAloneMovesToTheTopLevel() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let folder = Folder(name: "Kitchen"), sub = Folder(name: "Tiles", parent: folder)
        context.insert(folder)
        context.insert(sub)
        folder.moveToTrashWithContents(at: trashed)
        sub.restoreFromTrash(at: restored)
        #expect(!sub.isInTrash && sub.parent == nil)
        #expect(folder.isInTrash)
    }

    @Test func aProjectTakesItsFoldersWithIt() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "House")
        context.insert(project)
        let folder = project.addFolder(named: "Kitchen")
        let note = Note(title: "Plans")
        context.insert(note)
        note.file(in: folder)

        project.moveToTrashWithContents(at: trashed)
        #expect(folder.deletedAt == trashed && note.deletedAt == trashed)
        project.restoreFromTrash(at: restored)
        #expect(!folder.isInTrash && !note.isInTrash)
    }
}
