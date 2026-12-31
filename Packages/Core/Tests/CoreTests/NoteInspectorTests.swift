import Foundation
import SwiftData
import Testing
@testable import Core

@MainActor
struct NoteInspectorTests {

    private let mac = DeviceIdentity(id: "mac", name: "Mac")

    // MARK: - Type

    @Test func theTypeChangesFreelyWithinOneFormat() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Ideas", type: .brainstorm)
        container.mainContext.insert(note)
        note.edit(markdown: "- one", by: mac)
        #expect(note.changeType(to: .note))
        #expect(note.type == .note)
        #expect(note.content == "- one")              // the body is untouched
    }

    /// Helix changed the type alone, so a rich-text body opened in the Markdown editor.
    @Test func aNoteWithWordsKeepsItsFormat() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Letter")
        container.mainContext.insert(note)
        note.edit(content: "{envelope}", plainText: "Dear Sam", by: mac)
        #expect(!note.canChangeType(to: .brainstorm))
        #expect(!note.changeType(to: .brainstorm))
        #expect(note.type == .compose)
        #expect(note.content == "{envelope}")
    }

    @Test func aNoteWithOnlyAPictureKeepsItsFormat() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Photo")
        container.mainContext.insert(note)
        note.addFile(Data([1]), filename: "photo.png")
        note.edit(content: "{envelope with a picture}", plainText: "", by: mac)
        #expect(!note.canChangeType(to: .note))
    }

    @Test func anEmptyNoteCanChangeFormatAndStartsClean() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "New")
        container.mainContext.insert(note)
        note.edit(content: "{empty envelope}", plainText: "  \n", by: mac)
        let before = note.updatedAt
        #expect(note.changeType(to: .brainstorm, at: before.addingTimeInterval(5)))
        #expect(note.type == .brainstorm)
        #expect(note.content.isEmpty)
        #expect(note.updatedAt > before)
    }

    @Test func aDailyNoteStaysANote() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Today")
        container.mainContext.insert(note)
        note.makeDailyNote(for: .now)
        #expect(!note.canChangeType(to: .brainstorm))
        #expect(note.canChangeType(to: .note))
    }

    // MARK: - Folders

    @Test func folderChoicesFollowTheNotesProject() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "App")
        let inProject = Folder(name: "Specs")
        let loose = Folder(name: "Home")
        let archived = Folder(name: "Old")
        let trashed = Folder(name: "Gone")
        [project].forEach(context.insert)
        [inProject, loose, archived, trashed].forEach(context.insert)
        inProject.assign(to: project)
        archived.isArchived = true
        trashed.moveToTrash()
        let all = [inProject, loose, archived, trashed]

        #expect(Folder.choices(forNoteIn: project, current: nil, among: all) == [inProject])
        // A note outside any project can be filed in folders outside any project (Helix
        // offered no folders at all).
        #expect(Folder.choices(forNoteIn: nil, current: nil, among: all) == [loose])
        // The current folder stays listed, so the picker always shows its value.
        #expect(Folder.choices(forNoteIn: project, current: loose, among: all) == [loose, inProject])
    }

    @Test func nestedFoldersShowTheirPathAndALoopStops() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let work = Folder(name: "Work")
        let clients = Folder(name: "Clients", parent: work)
        container.mainContext.insert(work)
        container.mainContext.insert(clients)
        #expect(clients.pathName == "Work › Clients")
        // A loop that sync merged from two devices.
        work.parent = clients
        #expect(clients.pathName == "Work › Clients")
    }

    // MARK: - Linked items

    @Test func linkedTasksLeaveOutTheTrashAndPutOpenOnesFirst() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Trip")
        container.mainContext.insert(note)
        let done = try #require(note.makeTask(titled: "Book flights"))
        done.complete()
        let later = try #require(note.makeTask(titled: "Pack"))
        later.dueDate = .now.addingTimeInterval(86_400 * 2)
        let soon = try #require(note.makeTask(titled: "Passport"))
        soon.dueDate = .now.addingTimeInterval(86_400)
        let undated = try #require(note.makeTask(titled: "Charger"))
        let gone = try #require(note.makeTask(titled: "Old"))
        gone.moveToTrash()
        #expect(note.liveLinkedTasks.map(\.title) == [soon.title, later.title, undated.title, done.title])
    }

    @Test func linkedPlansLeaveOutTheTrash() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Research")
        let kept = BuildPlan(title: "Kept")
        let gone = BuildPlan(title: "Gone")
        [kept, gone].forEach(container.mainContext.insert)
        container.mainContext.insert(note)
        kept.link(note)
        gone.link(note)
        gone.moveToTrash()
        #expect(note.liveLinkedPlans.map(\.title) == ["Kept"])
    }
}

@MainActor
struct NoteRenameTests {
    @Test func renamingTouchesOnlyWhenTheTitleChanges() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Plan")
        container.mainContext.insert(note)
        let start = Date.distantPast
        note.updatedAt = start
        note.rename(to: "Plan")
        #expect(note.updatedAt == start)
        note.rename(to: "Launch plan")
        #expect(note.title == "Launch plan")
        #expect(note.updatedAt > start)
    }
}
