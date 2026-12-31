import Foundation
import SwiftData
import Testing
@testable import Core

/// Without unique ids (iCloud doesn't allow them) duplicates can sync in. DuplicateRepair
/// merges them so nothing linked to an extra copy is lost.
struct DuplicateRepairTests {

    /// Held by the suite so it outlives every model a test touches.
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try CoreSchema.makeInMemoryContainer()
    }

    private func all<T: PersistentModel>(_ type: T.Type) throws -> [T] {
        try context.fetch(FetchDescriptor<T>())
    }

    /// Two copies of one item (same id); `make` builds a copy with the given id.
    private func twins<T: SyncedRecord>(_ make: (UUID) -> T) -> (newer: T, older: T) {
        let id = UUID()
        let newer = make(id), older = make(id)
        older.updatedAt = newer.updatedAt.addingTimeInterval(-60)
        return (newer, older)
    }

    @Test func withNoDuplicatesNothingChanges() throws {
        context.insert(Note(title: "One"))
        context.insert(Tag(name: "work"))
        try context.save()

        #expect(DuplicateRepair.run(in: context) == .init())
        #expect(try all(Note.self).count == 1)
        #expect(try all(Core.Tag.self).count == 1)
    }

    @Test func twoTagsWithOneNameBecomeOneKeepingEveryNoteAndTask() throws {
        let first = Tag(name: "Work"), second = Tag(name: "work")
        second.createdAt = first.createdAt.addingTimeInterval(10)
        let note = Note(title: "Note"), task = UserTask(title: "Task")
        [first, second].forEach(context.insert)
        context.insert(note)
        context.insert(task)
        note.addTag(first)
        task.addTag(second)
        try context.save()

        #expect(DuplicateRepair.run(in: context).merged == ["Tag": 1])
        let tags = try all(Core.Tag.self)
        #expect(tags.map(\.id) == [first.id])   // the oldest is kept, on every device
        #expect((tags[0].notes ?? []).map(\.id) == [note.id])
        #expect((tags[0].tasks ?? []).map(\.id) == [task.id])
    }

    @Test func aTrashedTagNeverAbsorbsALiveOne() throws {
        let trashed = Tag(name: "swift"), live = Tag(name: "swift")
        live.createdAt = trashed.createdAt.addingTimeInterval(10)
        [trashed, live].forEach(context.insert)
        trashed.moveToTrash()
        try context.save()

        DuplicateRepair.run(in: context)
        #expect(try all(Core.Tag.self).map(\.id) == [live.id])
    }

    @Test func aDuplicateNoteKeepsTheNewestTextAndEveryPictureAndTag() throws {
        let (newer, older) = twins { id in let item = Note(title: ""); item.id = id; return item }
        newer.title = "New"
        older.title = "Old"
        context.insert(older)
        context.insert(newer)
        let picture = NoteAttachment(filename: "a.png", mimeType: "image/png", data: Data([1, 2, 3]))
        context.insert(picture)
        older.attach(picture)
        let tag = Tag(name: "keep")
        context.insert(tag)
        older.addTag(tag)
        newer.updatedAt = .now.addingTimeInterval(60)   // the setup touched the older copy
        try context.save()

        #expect(DuplicateRepair.run(in: context).merged == ["Note": 1])
        let notes = try all(Note.self)
        #expect(notes.count == 1)
        #expect(notes[0].title == "New")
        #expect((notes[0].attachments ?? []).map(\.id) == [picture.id])
        #expect((notes[0].tags ?? []).map(\.name) == ["keep"])
        #expect(try all(NoteAttachment.self).count == 1)
    }

    @Test func aDuplicatePlansTasksMoveToTheKeptPlan() throws {
        let (newer, older) = twins { id in let item = BuildPlan(title: "Plan"); item.id = id; return item }
        context.insert(newer)
        context.insert(older)
        let task = DevTask(title: "On the older copy")
        context.insert(task)
        older.addTask(task)
        let project = Project(title: "Helix")
        context.insert(project)
        older.assign(to: project)
        try context.save()

        #expect(DuplicateRepair.run(in: context).merged == ["BuildPlan": 1])
        try context.save()
        let plans = try all(BuildPlan.self)
        #expect(plans.count == 1)
        #expect((plans[0].tasks ?? []).map(\.title) == ["On the older copy"])
        #expect(plans[0].project === project)
        #expect(try all(DevTask.self).first?.buildPlan === plans[0])
    }

    @Test func aDuplicateProjectsTasksAndFoldersSurvive() throws {
        let (newer, older) = twins { id in let item = Project(title: "Helix"); item.id = id; return item }
        context.insert(newer)
        context.insert(older)
        let task = UserTask(title: "Task")
        let folder = Folder(name: "Docs")
        context.insert(task)
        context.insert(folder)
        task.assign(to: older)
        folder.assign(to: older)
        try context.save()

        #expect(DuplicateRepair.run(in: context).merged == ["Project": 1])
        try context.save()
        #expect(try all(Project.self).count == 1)
        #expect(try all(UserTask.self).first?.project === newer)
        #expect(try all(Folder.self).first?.project === newer)
    }

    /// A release's checklist and submissions cascade: merged copies must hand them over first.
    @Test func aDuplicateReleaseHandsOverItsParts() throws {
        let (newer, older) = twins { id in let item = Release(version: "1.0", kind: .hotfix); item.id = id; return item }
        context.insert(newer)
        context.insert(older)
        older.seedChecklist()
        older.recordSubmission().decide(.rejected)
        newer.updatedAt = .now.addingTimeInterval(60)   // the setup touched the older copy
        try context.save()

        DuplicateRepair.run(in: context)
        try context.save()
        #expect(try all(Release.self).count == 1)
        #expect(newer.checklist?.count == ReleaseChecklistTemplate.titles(for: .hotfix).count)
        #expect(newer.submissions?.count == 1)
        #expect(try all(ReleaseChecklistItem.self).count == ReleaseChecklistTemplate.titles(for: .hotfix).count)
        #expect(try all(ReviewSubmission.self).count == 1)
    }

    @Test func aReplacedDecisionKeepsItsLinks() throws {
        let (newer, older) = twins { id in let item = Decision(title: "Use SwiftData"); item.id = id; return item }
        let original = Decision(title: "Use Core Data")
        [newer, older, original].forEach(context.insert)
        original.replace(with: older)
        newer.updatedAt = .now.addingTimeInterval(60)   // stays the newest after the replace
        try context.save()

        DuplicateRepair.run(in: context)
        #expect(try all(Decision.self).count == 2)
        #expect(original.replacedBy === newer)
        #expect(newer.replaces?.contains { $0 === original } == true)
    }

    @Test func everyDeviceKeepsTheSameCopy() {
        let id = UUID()
        let a = UserTask(title: "A"), b = UserTask(title: "B")
        a.id = id
        b.id = id
        a.updatedAt = Date(timeIntervalSince1970: 100)
        b.updatedAt = Date(timeIntervalSince1970: 100)
        a.createdAt = Date(timeIntervalSince1970: 1)
        b.createdAt = Date(timeIntervalSince1970: 2)
        // Same order whichever way the fetch returns them.
        #expect([a, b].sorted(by: DuplicateRepair.comesFirst).first === a)
        #expect([b, a].sorted(by: DuplicateRepair.comesFirst).first === a)
    }

    /// Two copies no rule can tell apart: deleting one here could delete the other on the next
    /// Mac. Instead one is touched, and the next run merges deterministically.
    @Test func anExactTieIsDeferredNotDeleted() throws {
        let id = UUID()
        let stamp = Date(timeIntervalSince1970: 1_000)
        let a = UserTask(title: "Same"), b = UserTask(title: "Same")
        for task in [a, b] {
            task.id = id
            task.createdAt = stamp
            task.updatedAt = stamp
            context.insert(task)
        }
        try context.save()

        let first = DuplicateRepair.run(in: context)
        #expect(first.total == 0)
        #expect(first.deferred == ["UserTask": 1])
        #expect(try all(UserTask.self).count == 2)

        #expect(DuplicateRepair.run(in: context).total == 1)
        #expect(try all(UserTask.self).count == 1)
    }

    @Test func runningTwiceIsSafe() throws {
        let (newer, older) = twins { id in let item = UserTask(title: "A"); item.id = id; return item }
        context.insert(newer)
        context.insert(older)
        try context.save()

        #expect(DuplicateRepair.run(in: context).total == 1)
        #expect(DuplicateRepair.run(in: context).total == 0)
        #expect(try all(UserTask.self).count == 1)
    }
}

/// Moving an item to a new owner must take it off the old owner's list.
struct MoveBetweenOwnersTests {

    @Test func aTaskMovedBetweenPlansLeavesTheFirst() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let first = BuildPlan(title: "First"), second = BuildPlan(title: "Second")
        let task = DevTask(title: "Move me")
        [first, second].forEach(context.insert)
        context.insert(task)
        first.addTask(task)
        second.addTask(task)
        #expect(first.tasks?.isEmpty == true)
        #expect(task.buildPlan === second)
    }

    @Test func aPictureMovedBetweenNotesLeavesTheFirst() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let first = Note(title: "First"), second = Note(title: "Second")
        let picture = NoteAttachment(filename: "a.png", mimeType: "image/png", data: Data())
        [first, second].forEach(context.insert)
        context.insert(picture)
        first.attach(picture)
        second.attach(picture)
        #expect(first.attachments?.isEmpty == true)
        #expect(picture.note === second)
    }

    @Test func aChecklistItemMovedBetweenReleasesLeavesTheFirst() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let first = Release(version: "1.0"), second = Release(version: "1.1")
        [first, second].forEach(context.insert)
        let item = ReleaseChecklistItem(title: "Screenshots")
        first.addChecklistItem(item)
        second.addChecklistItem(item)
        #expect(first.checklist?.isEmpty == true)
        #expect(item.release === second)
    }
}
