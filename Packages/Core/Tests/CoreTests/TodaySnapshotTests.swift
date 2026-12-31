import Foundation
import SwiftData
import Testing
@testable import Core

@MainActor
struct TodaySnapshotTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago") ?? .current
        return calendar
    }

    @Test func countsMatchTheSidebarAndSkipTheTrash() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 22, hour: 9)))

        let overdue = UserTask(title: "Late", dueDate: now.addingTimeInterval(-3600))
        let soon = UserTask(title: "Soon", dueDate: now.addingTimeInterval(2 * 86_400))
        let flagged = UserTask(title: "Flagged")
        flagged.isFlagged = true
        let done = UserTask(title: "Done")
        let trashed = UserTask(title: "Gone")
        [overdue, soon, flagged, done, trashed].forEach { context.insert($0) }
        done.complete(at: now)
        trashed.moveToTrash(at: now)

        let waiting = Capture(text: "Idea"), binned = Capture(text: "Old")
        [waiting, binned].forEach { context.insert($0) }
        binned.moveToTrash(at: now)

        let building = BuildPlan(title: "App", status: .building), shipped = BuildPlan(title: "Old", status: .shipped)
        let open = IssueLog(title: "Crash"), fixed = IssueLog(title: "Fixed")
        let decision = Decision(title: "Use SwiftData")
        [building, shipped].forEach { context.insert($0) }
        [open, fixed].forEach { context.insert($0) }
        context.insert(decision)
        fixed.resolve(at: now)

        let all = [overdue, soon, flagged, done, trashed]
        let snapshot = TodaySnapshot(projects: [], tasks: all, captures: [waiting, binned], plans: [building, shipped],
                                     issues: [open, fixed], decisions: [decision], releases: [], devTasks: [],
                                     now: now, calendar: calendar)
        #expect(snapshot.tasks == TaskBadges(tasks: all, now: now, calendar: calendar))
        #expect(snapshot.tasks.allTasks == 3 && snapshot.tasks.overdue == 1)
        #expect(snapshot.tasks.upcoming == 1 && snapshot.tasks.flagged == 1)
        #expect(snapshot.openTasks.count == 3)
        #expect(snapshot.capturesWaiting == 1)
        #expect(snapshot.dev.plans == 1 && snapshot.dev.openIssues == 1 && snapshot.dev.decisions == 1)
    }

    /// Helix's comparison wasn't a consistent order, so the list could jump between redraws.
    @Test func activeProjectsKeepOneOrderOnEveryDevice() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let b = Project(title: "Beta"), a = Project(title: "Alpha"), first = Project(title: "Zed")
        let archived = Project(title: "Archived"), trashed = Project(title: "Trashed")
        [b, a, first, archived, trashed].forEach { context.insert($0) }
        first.sortOrder = -1
        archived.isArchived = true
        trashed.moveToTrash()

        let snapshot = TodaySnapshot(projects: [b, trashed, a, archived, first], tasks: [], captures: [], plans: [],
                                     issues: [], decisions: [], releases: [], devTasks: [])
        #expect(snapshot.activeProjects.map(\.title) == ["Zed", "Alpha", "Beta"])
        let shuffled = TodaySnapshot(projects: [first, a, b], tasks: [], captures: [], plans: [],
                                     issues: [], decisions: [], releases: [], devTasks: [])
        #expect(shuffled.activeProjects.map(\.title) == snapshot.activeProjects.map(\.title))
    }
}

@MainActor
struct TodayListsTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago") ?? .current
        return calendar
    }

    @Test func dueByTodayPutsOverdueFirstAndStopsAtMidnight() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 22, hour: 9)))
        let late = UserTask(title: "Late", dueDate: now.addingTimeInterval(-86_400))
        let tonight = UserTask(title: "Tonight", dueDate: now.addingTimeInterval(10 * 3600))
        let tomorrow = UserTask(title: "Tomorrow", dueDate: now.addingTimeInterval(16 * 3600))
        let done = UserTask(title: "Done", dueDate: now)
        let undated = UserTask(title: "Someday")
        done.complete(at: now)
        let due = TodaySnapshot.dueByToday([tomorrow, tonight, undated, done, late], now: now, calendar: calendar)
        #expect(due.map(\.title) == ["Late", "Tonight"])
    }

    @Test func notesWrittenTodayComeFirstOtherwiseTheLatest() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 22, hour: 9)))
        let old = Note(title: "Old"), older = Note(title: "Older")
        old.createdAt = now.addingTimeInterval(-3 * 86_400)
        old.updatedAt = now.addingTimeInterval(-86_400)
        older.createdAt = now.addingTimeInterval(-5 * 86_400)
        older.updatedAt = now.addingTimeInterval(-2 * 86_400)
        let fallback = TodaySnapshot.notesForToday([older, old], now: now, calendar: calendar)
        #expect(!fallback.savedToday && fallback.notes.map(\.title) == ["Old", "Older"])

        let fresh = Note(title: "Fresh")
        fresh.createdAt = now
        let today = TodaySnapshot.notesForToday([older, fresh, old], now: now, calendar: calendar)
        #expect(today.savedToday && today.notes.map(\.title) == ["Fresh"])
    }

    @Test func theGreetingNeverSaysNight() {
        #expect(TodaySnapshot.Greeting(hour: 4) == .morning)
        #expect(TodaySnapshot.Greeting(hour: 12) == .afternoon)
        #expect(TodaySnapshot.Greeting(hour: 23) == .evening)
    }
}
