import Foundation
import SwiftData
import Testing
@testable import Core

@MainActor
struct TaskListTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago") ?? .current
        return calendar
    }

    private func at(day: Int, _ hour: Int = 12) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour)))
    }

    /// Stored in the app's settings: never rename them.
    @Test func sortOrderRawValuesAreLocked() {
        #expect(TaskSortOrder.allCases.map(\.rawValue) == ["due", "priority", "title", "created", "manual"])
    }

    @Test func eachListHoldsItsOwnTasks() throws {
        let now = try at(day: 21, 9)
        let overdue = UserTask(title: "Late", dueDate: try at(day: 20))
        let soon = UserTask(title: "Soon", dueDate: try at(day: 23))
        let later = UserTask(title: "Later", dueDate: try at(day: 30))
        let flagged = UserTask(title: "Flag")
        flagged.setFlagged(true)
        let done = UserTask(title: "Done", dueDate: try at(day: 22))
        done.complete()
        let trashed = UserTask(title: "Gone", dueDate: try at(day: 22))
        trashed.moveToTrash()
        let all = [overdue, soon, later, flagged, done, trashed]

        func titles(_ scope: TaskListing.Scope) -> ([String], [String]) {
            let split = TaskListing.split(all, for: scope, now: now, calendar: calendar)
            return (split.open.map(\.title).sorted(), split.completed.map(\.title))
        }
        #expect(titles(.upcoming).0 == ["Soon"])           // the next 7 days, open only
        #expect(titles(.overdue).0 == ["Late"])
        #expect(titles(.flagged).0 == ["Flag"])
        #expect(titles(.all).0 == ["Flag", "Late", "Later", "Soon"])
        #expect(titles(.all).1 == ["Done"])                // its own group
        #expect(titles(.upcoming).1.isEmpty)               // time lists hold what's still to do
    }

    @Test func sortingPutsUndatedTasksLastAndBreaksTiesByID() throws {
        let undated = UserTask(title: "B")
        let early = UserTask(title: "C", dueDate: try at(day: 22))
        let late = UserTask(title: "A", dueDate: try at(day: 25))
        #expect(TaskListing.sorted([undated, late, early], by: .due).map(\.title) == ["C", "A", "B"])
        #expect(TaskListing.sorted([early, late, undated], by: .title).map(\.title) == ["A", "B", "C"])
        let urgent = UserTask(title: "U", priority: .urgent)
        #expect(TaskListing.sorted([undated, urgent], by: .priority).first === urgent)
    }

    @Test func theFilterSearchesTitleDetailsProjectAndTags() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let task = UserTask(title: "Book flights")
        let tag = Core.Tag(name: "voyage")
        container.mainContext.insert(task)
        container.mainContext.insert(tag)
        task.setDetails("Window seat")
        task.addTag(tag)
        #expect(TaskListing.matching([task], query: "WINDOW").count == 1)
        #expect(TaskListing.matching([task], query: "book voyage").count == 1)
        #expect(TaskListing.matching([task], query: "train").isEmpty)
    }

    /// Helix's New Task in Flagged or a tag's list made a task that wasn't in that list.
    @Test func aNewTaskBelongsToTheListItsMadeIn() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let tag = Core.Tag(name: "trip")
        let folder = Folder(name: "Home")
        context.insert(tag)
        context.insert(folder)

        let flagged = try #require(UserTask.makeNew(titled: " Call ", in: .flagged, context: context))
        #expect(flagged.title == "Call" && flagged.isFlagged)
        let tagged = try #require(UserTask.makeNew(titled: "Pack", in: .tag(tag.id), context: context))
        #expect((tag.tasks ?? []).contains { $0 === tagged })
        let filed = try #require(UserTask.makeNew(titled: "Fix tap", in: .folder(folder.id), context: context))
        #expect(filed.folder === folder && (folder.notes ?? []).isEmpty && (folder.tasks ?? []).contains { $0 === filed })
        #expect(UserTask.makeNew(titled: "  ", in: .all, context: context) == nil)
        // The newest is on top of a manual list.
        #expect(TaskListing.sorted([flagged, tagged, filed], by: .manual).first === filed)
        #expect(!TaskListing.Scope.overdue.acceptsNewTasks)
    }

    @Test func editsTouchOnlyWhenSomethingChanges() {
        let task = UserTask(title: "Plan")
        task.updatedAt = .distantPast
        task.rename(to: "Plan")
        task.setDetails("")
        task.setDueDate(nil)
        #expect(task.updatedAt == .distantPast)
        task.rename(to: "Plan launch")
        #expect(task.updatedAt > .distantPast)
        task.setDetails("Notes")
        #expect(task.details == "Notes")
        task.setDetails("")
        #expect(task.details == nil)
    }

    @Test func draggingRenumbersOnlyTheTasksThatMoved() {
        let tasks = ["One", "Two", "Three"].map { UserTask(title: $0) }
        for (index, task) in tasks.enumerated() { task.sortIndex = index }
        TaskListing.move(tasks, fromOffsets: [2], toOffset: 0)
        #expect(TaskListing.sorted(tasks, by: .manual).map(\.title) == ["Three", "One", "Two"])
    }
}
