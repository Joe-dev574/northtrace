import Foundation
import SwiftData
import Testing
@testable import Core

struct TaskPriorityTests {

    /// Stored numbers match Helix 1's, so the importer copies them unchanged. Never renumber.
    @Test func storedValuesNeverChange() {
        #expect(TaskPriority.allCases.map(\.rawValue) == [1, 2, 3, 4])
        #expect(TaskPriority.allCases == [.urgent, .high, .medium, .low])
    }

    /// Helix's model said High while its screens said Low; NorthTrace has one default.
    @Test func oneDefaultEverywhere() {
        #expect(TaskPriority.defaultPriority == .low)
        #expect(UserTask(title: "a").priority == .low)
    }

    @Test(arguments: [(-3, TaskPriority.urgent), (0, .urgent), (3, .medium), (9, .low)])
    func outOfRangeStoredValuesAreClamped(stored: Int, expected: TaskPriority) {
        #expect(TaskPriority(storedValue: stored) == expected)
    }

    @Test func namesAreUnique() {
        #expect(Set(TaskPriority.allCases.map(\.displayName)).count == 4)
    }
}

struct UserTaskTests {

    @Test func completingSetsAndReopeningClearsTheDate() {
        let task = UserTask(title: "Ship")
        let done = Date(timeIntervalSince1970: 5_000)
        task.complete(at: done)
        #expect(task.isCompleted && task.completedAt == done)
        task.reopen()
        #expect(!task.isCompleted && task.completedAt == nil)
    }

    @Test func overdueOnlyWhenOpenAndPastDue() {
        let now = Date(timeIntervalSince1970: 100_000)
        let task = UserTask(title: "a", dueDate: now.addingTimeInterval(-60))
        #expect(task.isOverdue(now: now))
        task.complete(at: now)
        #expect(!task.isOverdue(now: now))
        #expect(!UserTask(title: "no date").isOverdue(now: now))
    }

    @Test func upcomingMeansTheNextSevenDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 15, hour: 9)))
        func task(dueInHours hours: Double) -> UserTask {
            UserTask(title: "a", dueDate: now.addingTimeInterval(hours * 3600))
        }
        #expect(task(dueInHours: 1).isUpcoming(now: now, calendar: calendar))
        #expect(task(dueInHours: 158).isUpcoming(now: now, calendar: calendar))    // Nov 21, 23:00
        #expect(!task(dueInHours: 160).isUpcoming(now: now, calendar: calendar))   // Nov 22, 01:00
        #expect(!task(dueInHours: -1).isUpcoming(now: now, calendar: calendar))    // already overdue
    }

    @Test func flagSurvivesTheTrash() {
        let task = UserTask(title: "a")
        task.isFlagged = true
        task.moveToTrash()
        task.restore()
        #expect(task.isFlagged)
    }

    @Test func linksSetBothSidesWithoutDuplicates() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let task = UserTask(title: "Write spec")
        let note = Note(title: "Spec")
        let tag = Tag(name: "work")
        let folder = Folder(name: "Inbox")
        context.insert(task)
        context.insert(note)
        context.insert(tag)
        context.insert(folder)

        task.link(note)
        task.link(note)
        task.addTag(tag)
        task.file(in: folder)
        try context.save()

        #expect(task.linkedNotes?.count == 1 && note.linkedTasks?.count == 1)
        #expect(tag.tasks?.count == 1 && folder.tasks?.count == 1)

        task.unlink(note)
        task.removeTag(tag)
        task.file(in: nil)
        try context.save()
        #expect(note.linkedTasks?.isEmpty == true)
        #expect(tag.tasks?.isEmpty == true)
        #expect(folder.tasks?.isEmpty == true)
    }

    /// Lists sort by the stored number: most urgent first.
    @Test func tasksSortByPriority() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        context.insert(UserTask(title: "low", priority: .low))
        context.insert(UserTask(title: "urgent", priority: .urgent))
        context.insert(UserTask(title: "medium", priority: .medium))
        try context.save()
        let sorted = try context.fetch(FetchDescriptor<UserTask>(sortBy: [SortDescriptor(\.priorityRawValue)]))
        #expect(sorted.map(\.title) == ["urgent", "medium", "low"])
    }

    /// Purging a note or a folder never purges the tasks linked to it.
    @Test func purgingANoteOrFolderKeepsTheTask() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let task = UserTask(title: "keep me")
        let note = Note(title: "gone")
        let folder = Folder(name: "gone")
        context.insert(task)
        context.insert(note)
        context.insert(folder)
        task.link(note)
        task.file(in: folder)
        try context.save()

        context.delete(note)
        context.delete(folder)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<UserTask>()) == 1)
        #expect(task.folder == nil && task.linkedNotes?.isEmpty == true)
    }
}
