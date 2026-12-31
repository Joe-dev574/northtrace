import Foundation
import SwiftData
import Testing
@testable import Core

@MainActor
struct UserTaskActionTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago") ?? .current
        return calendar
    }

    private func date(_ hour: Int, _ minute: Int = 0) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 21, hour: hour, minute: minute)))
    }

    /// Helix set midnight, which had already passed: the task was overdue on arrival.
    @Test func addToTodayIsNeverOverdueOnArrival() throws {
        let task = UserTask(title: "Call")
        let morning = try date(9)
        task.scheduleForToday(now: morning, calendar: calendar)
        #expect(task.dueDate == (try date(17)))
        #expect(!task.isOverdue(now: morning))

        let evening = try date(19, 30)
        task.scheduleForToday(now: evening, calendar: calendar)
        #expect(task.dueDate == (try date(23, 59)))
        #expect(!task.isOverdue(now: evening))
    }

    @Test func flaggingTouchesTheTask() {
        let task = UserTask(title: "Call")
        task.updatedAt = .distantPast
        task.setFlagged(true)
        #expect(task.isFlagged)
        #expect(task.updatedAt > .distantPast)
        let stamp = task.updatedAt
        task.setFlagged(true)                                  // no change, no touch
        #expect(task.updatedAt == stamp)
    }

    @Test func duplicatingCopiesEverythingButCompletionAndLinksBothWays() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let task = UserTask(title: "Pack", dueDate: try date(17), priority: .high)
        let tag = Core.Tag(name: "trip")
        let note = Note(title: "Trip")
        let project = Project(title: "Holiday")
        [task].forEach(context.insert)
        context.insert(tag); context.insert(note); context.insert(project)
        task.details = "Passport"
        task.setFlagged(true)
        task.addTag(tag)
        task.link(note)
        task.assign(to: project)
        task.complete()

        let copy = task.duplicate()
        #expect(copy.title == "Pack copy")
        #expect(!copy.isCompleted)
        #expect(copy.details == "Passport" && copy.isFlagged && copy.priority == .high && copy.dueDate == task.dueDate)
        #expect(copy.project === project && (project.tasks ?? []).contains { $0 === copy })
        #expect((tag.tasks ?? []).contains { $0 === copy })
        #expect((note.linkedTasks ?? []).contains { $0 === copy })
    }

    @Test func aNoteFromATaskHoldsItsDetailsAndLinksBack() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let task = UserTask(title: "Plan the launch")
        container.mainContext.insert(task)
        task.details = "Venue, guests, cake"
        let note = task.makeNote(by: DeviceIdentity(id: "mac", name: "Mac"))
        #expect(note.title == "Plan the launch")
        #expect(note.plainText == "Venue, guests, cake")
        #expect((task.linkedNotes ?? []).contains { $0 === note })
        #expect((note.linkedTasks ?? []).contains { $0 === task })
    }
}
