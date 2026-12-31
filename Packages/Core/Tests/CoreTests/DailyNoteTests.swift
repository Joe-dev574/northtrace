import Foundation
import SwiftData
import Testing
@testable import Core

@MainActor
struct DailyNoteTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago") ?? .current
        return calendar
    }

    private let device = DeviceIdentity(id: "test-mac", name: "Test")

    @Test func theSummaryCountsOnlyYesterdayAndTodaysTasks() throws {
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 23, hour: 9)))
        let yesterday = now.addingTimeInterval(-86_400)
        let doneYesterday = UserTask(title: "Ship it"), doneToday = UserTask(title: "Coffee")
        doneYesterday.complete(at: yesterday)
        doneToday.complete(at: now)
        let dueToday = UserTask(title: "Call Sam", dueDate: now.addingTimeInterval(3600))
        let flagged = UserTask(title: "Think about pricing")
        flagged.isFlagged = true
        let issue = IssueLog(title: "Crash on launch")
        issue.resolve(at: yesterday)
        let decision = Decision(title: "Use SwiftData", decidedAt: yesterday)

        let summary = DailySummary(tasks: [doneYesterday, doneToday, dueToday, flagged], plans: [], issues: [issue],
                                   devTasks: [], decisions: [decision], now: now, calendar: calendar)
        #expect(summary.tasksDone == ["Ship it"])
        #expect(summary.issuesResolved == ["Crash on launch"])
        #expect(summary.decisionsMade == ["Use SwiftData"])
        #expect(summary.forToday == ["Call Sam", "Think about pricing"])
        #expect(summary.hasWins)
    }

    /// No placeholder lines written in as text (decision 62563E70).
    @Test func theMarkdownHasHeadingsButNoPromptLines() {
        let empty = DailySummary().markdown
        #expect(empty.contains("Nothing was closed out yesterday."))
        #expect(empty.contains("Nothing is due today."))
        #expect(!empty.contains("- [ ] \n") && !empty.hasSuffix("- [ ] "))
        #expect(!empty.contains("\n- \n"))
        let full = DailySummary(tasksDone: ["Ship it"], forToday: ["Call Sam"]).markdown
        #expect(full.contains("- [x] Ship it") && full.contains("- [ ] Call Sam"))
    }

    @Test func todaysNoteIsFoundByItsKeyAndMadeOnce() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 23, hour: 9)))

        let first = Note.openDaily(for: now, summary: { DailySummary(forToday: ["Call Sam"]) }, by: device,
                                   calendar: calendar, context: context)
        #expect(first.isNew && first.note.isDailyNote && first.note.type == .note)
        #expect(first.note.id == Note.dailyID(forKey: "2026-11-23"))
        #expect(first.note.plainText.contains("Call Sam"))

        // Renamed, it's still today's note; opening again doesn't make another or rewrite it.
        first.note.rename(to: "My day")
        let again = Note.openDaily(for: now.addingTimeInterval(3600), summary: { DailySummary(forToday: ["Other"]) },
                                   by: device, calendar: calendar, context: context)
        #expect(!again.isNew && again.note === first.note)
        #expect(!again.note.plainText.contains("Other"))

        // Tomorrow is a different note.
        let tomorrow = Note.openDaily(for: now.addingTimeInterval(86_400), summary: { DailySummary() }, by: device,
                                      calendar: calendar, context: context)
        #expect(tomorrow.isNew && tomorrow.note !== first.note)
    }
}

@MainActor
struct DailyNoteFollowUpTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago") ?? .current
        return calendar
    }

    /// Joseph, 2026-11-23: a captured post's line breaks split "- [x]" items in the note.
    @Test func titlesStayOnOneLine() {
        #expect(DailySummary.oneLine("Antoine v.d. SwiftLee\n5 likes · 2 replies") == "Antoine v.d. SwiftLee 5 likes · 2 replies")
        let markdown = DailySummary(tasksDone: [DailySummary.oneLine("A\nB")]).markdown
        #expect(markdown.contains("- [x] A B"))
    }

    /// Today's tasks are linked to the note, so its "tasks found" doesn't offer them again.
    @Test func todaysTasksAreLinkedAndNotFoundAgain() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 23, hour: 9)))
        let due = UserTask(title: "Finish the website\nand Privacy page", dueDate: now.addingTimeInterval(3600))
        context.insert(due)

        let opened = Note.openDaily(for: now, summary: {
            DailySummary(tasks: [due], plans: [], issues: [], devTasks: [], decisions: [], now: now, calendar: self.calendar)
        }, by: DeviceIdentity(id: "test-mac", name: "Test"), calendar: calendar, context: context)
        #expect(opened.note.liveLinkedTasks.contains { $0 === due })

        let lines = opened.note.plainText.components(separatedBy: "\n").map { line -> NoteTaskExtractor.Line in
            line.hasPrefix("- [ ] ") ? .init(String(line.dropFirst(6)), checklist: false) : .init(line)
        }
        #expect(opened.note.taskProposals(in: lines).isEmpty)
    }
}

@MainActor
struct DailyNoteTrashTests {

    /// Today's note moved to the Trash: pressing Today's Note starts a fresh one with its own id.
    @Test func aTrashedDailyNoteIsReplacedWithoutSharingItsID() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago") ?? .current
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 23, hour: 9)))
        let device = DeviceIdentity(id: "test-mac", name: "Test")

        let first = Note.openDaily(for: now, summary: { DailySummary() }, by: device, calendar: calendar, context: context)
        first.note.moveToTrash()
        let fresh = Note.openDaily(for: now, summary: { DailySummary() }, by: device, calendar: calendar, context: context)
        #expect(fresh.isNew && fresh.note !== first.note)
        #expect(fresh.note.id != first.note.id)
        #expect(Note.daily(for: now, calendar: calendar, in: context) === fresh.note)
    }
}
