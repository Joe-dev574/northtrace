import Foundation
import SwiftData
import Testing
@testable import Core

struct TrashScheduleTests {

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// 23:00 on day 10, UTC.
    private let trashedAt = Date(timeIntervalSince1970: 10 * 86_400 + 23 * 3_600)

    private func day(_ number: Int, hour: Int = 9) -> Date {
        Date(timeIntervalSince1970: TimeInterval(number * 86_400 + hour * 3_600))
    }

    @Test func itemsStaySevenCalendarDays() {
        #expect(TrashSchedule.retentionDays == 7)
        #expect(TrashSchedule.daysLeft(deletedAt: trashedAt, now: day(10, hour: 23), calendar: utc) == 7)
        #expect(TrashSchedule.daysLeft(deletedAt: trashedAt, now: day(16), calendar: utc) == 1)
        #expect(TrashSchedule.daysLeft(deletedAt: trashedAt, now: day(17), calendar: utc) == 0)
        #expect(TrashSchedule.daysLeft(deletedAt: trashedAt, now: day(30), calendar: utc) == 0)
    }

    /// Helix's countdown counted days while its purge compared times; one rule now drives both.
    @Test func theCountdownAndThePurgeAgree() {
        for number in 10...20 {
            let now = day(number)
            let left = TrashSchedule.daysLeft(deletedAt: trashedAt, now: now, calendar: utc)
            #expect(TrashSchedule.isDue(deletedAt: trashedAt, now: now, calendar: utc) == (left == 0))
        }
    }

    @Test func aLiveItemHasNoCountdown() {
        let note = Note(title: "Live")
        #expect(note.daysUntilPurge(now: day(12), calendar: utc) == nil)
        note.moveToTrash(at: trashedAt)
        #expect(note.daysUntilPurge(now: day(12), calendar: utc) == 5)
    }
}

struct TrashPurgeTests {

    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private let now = Date(timeIntervalSince1970: 100 * 86_400 + 12 * 3_600)

    init() throws {
        container = try CoreSchema.makeInMemoryContainer()
    }

    private func all<T: PersistentModel>(_ type: T.Type) throws -> [T] {
        try context.fetch(FetchDescriptor<T>())
    }

    private func daysAgo(_ days: Double) -> Date { now.addingTimeInterval(-days * 86_400) }

    @Test func removesOnlyItemsPastTheirSevenDays() throws {
        let old = Note(title: "Old"), recent = Note(title: "Recent"), live = Note(title: "Live")
        let oldTask = UserTask(title: "Old task")
        [old, recent, live].forEach(context.insert)
        context.insert(oldTask)
        old.moveToTrash(at: daysAgo(8))
        recent.moveToTrash(at: daysAgo(2))
        oldTask.moveToTrash(at: daysAgo(30))
        try context.save()

        let report = TrashPurge.run(in: context, now: now)
        #expect(report.removed == ["Note": 1, "UserTask": 1])
        #expect(try all(Note.self).map(\.title).sorted() == ["Live", "Recent"])
        #expect(try all(UserTask.self).isEmpty)
    }

    @Test func everyModelIsCovered() throws {
        let issue = IssueLog(title: "Old issue")
        let decision = Decision(title: "Old decision")
        let tag = Tag(name: "old")
        context.insert(issue)
        context.insert(decision)
        context.insert(tag)
        for item in [issue, decision, tag] as [any SyncedRecord] { item.moveToTrash(at: daysAgo(9)) }
        try context.save()

        #expect(TrashPurge.run(in: context, now: now).total == 3)
        #expect(try all(IssueLog.self).isEmpty)
        #expect(try all(Decision.self).isEmpty)
        #expect(try all(Core.Tag.self).isEmpty)
    }

    /// A project trashed with its contents goes for good with them; a restored one doesn't.
    @Test func aContainerAndItsContentsGoTogether() throws {
        let project = Project(title: "Old app")
        let note = Note(title: "In the project")
        context.insert(project)
        context.insert(note)
        note.assign(to: project)
        project.moveToTrashWithContents(at: daysAgo(10))
        let restored = Project(title: "Brought back")
        context.insert(restored)
        restored.moveToTrash(at: daysAgo(10))
        restored.restore(at: daysAgo(1))
        try context.save()

        TrashPurge.run(in: context, now: now)
        #expect(try all(Project.self).map(\.title) == ["Brought back"])
        #expect(try all(Note.self).isEmpty)
    }

    /// A release's parts cascade with it; a part that was also trashed isn't deleted twice.
    @Test func aReleasesPartsGoWithIt() throws {
        let release = Release(version: "1.0", kind: .hotfix)
        context.insert(release)
        release.seedChecklist()
        release.sortedChecklist.first?.moveToTrash(at: daysAgo(9))
        release.moveToTrash(at: daysAgo(9))
        try context.save()

        TrashPurge.run(in: context, now: now)
        #expect(try all(Release.self).isEmpty)
        #expect(try all(ReleaseChecklistItem.self).isEmpty)
    }

    @Test func emptyTrashRemovesEverythingTrashedAndClearsUndo() throws {
        let manager = UndoManager()
        context.undoManager = manager
        let recent = Note(title: "Recent"), live = Note(title: "Live")
        context.insert(recent)
        context.insert(live)
        try context.save()
        recent.moveToTrash(at: daysAgo(1))
        try context.save()
        #expect(manager.canUndo)

        #expect(TrashPurge.emptyTrash(in: context).total == 1)
        #expect(try all(Note.self).map(\.title) == ["Live"])
        #expect(!manager.canUndo)
    }

    @Test func withNothingDueNothingChanges() throws {
        let note = Note(title: "Recent")
        context.insert(note)
        note.moveToTrash(at: daysAgo(1))
        try context.save()
        #expect(TrashPurge.run(in: context, now: now) == .init())
        #expect(try all(Note.self).count == 1)
    }
}
