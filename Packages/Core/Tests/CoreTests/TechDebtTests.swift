import Foundation
import Testing
@testable import Core

struct TechDebtTests {

    private let day: TimeInterval = 86_400

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// Helix measured a resolved issue to today through the protocol, but to its resolution on
    /// the issue itself. Both paths now give the same answer.
    @Test func ageIsTheSameThroughTheProtocol() {
        let created = Date(timeIntervalSince1970: 0)
        let issue = IssueLog(title: "x", createdAt: created)
        issue.resolve(at: created.addingTimeInterval(3 * day))
        let later = created.addingTimeInterval(30 * day)

        let asDebt: any DebtSurfaceable = issue
        #expect(issue.daysOpen(now: later, calendar: utc) == 3)
        #expect(asDebt.daysOpen(now: later, calendar: utc) == 3)
    }

    @Test func aTaskStopsAgeingWhenCompleted() {
        let task = DevTask(title: "Refactor", isTechDebt: true)
        task.createdAt = Date(timeIntervalSince1970: 0)
        task.complete(at: Date(timeIntervalSince1970: 2 * day))
        #expect(task.daysOpen(now: Date(timeIntervalSince1970: 10 * day), calendar: utc) == 2)
        #expect(!task.isDebtOpen)
        task.reopen()
        #expect(task.isDebtOpen)
    }

    @Test func listShowsOpenFlaggedLiveItemsOldestFirst() {
        let oldIssue = IssueLog(title: "Old shim", isTechDebt: true, createdAt: Date(timeIntervalSince1970: 1))
        let newIssue = IssueLog(title: "New hack", isTechDebt: true, createdAt: Date(timeIntervalSince1970: 3))
        let notDebt = IssueLog(title: "Plain bug", createdAt: Date(timeIntervalSince1970: 0))
        let resolved = IssueLog(title: "Fixed debt", isTechDebt: true, createdAt: Date(timeIntervalSince1970: 0))
        resolved.resolve()
        let trashed = IssueLog(title: "Trashed debt", isTechDebt: true, createdAt: Date(timeIntervalSince1970: 0))
        trashed.moveToTrash()
        let task = DevTask(title: "Split the view", isTechDebt: true)
        task.createdAt = Date(timeIntervalSince1970: 2)

        let open = TechDebt.items(issues: [newIssue, notDebt, resolved, trashed, oldIssue], tasks: [task])
        #expect(open.map(\.title) == ["Old shim", "Split the view", "New hack"])
        #expect(open.map(\.debtKind) == [.issue, .task, .issue])

        let all = TechDebt.items(issues: [newIssue, resolved, oldIssue], tasks: [task], includeClosed: true)
        #expect(all.map(\.title) == ["Fixed debt", "Old shim", "Split the view", "New hack"])
    }

    /// Helix's Tech Debt search skipped an issue's resolution; it now uses each model's own search.
    @Test func searchUsesEachModelsOwnFields() {
        let issue = IssueLog(title: "Sync", isTechDebt: true)
        issue.resolution = "Replaced the polling loop"
        let task = DevTask(title: "Clean up", isTechDebt: true)
        task.details = "Remove the polling timer"

        let found = TechDebt.items(issues: [issue], tasks: [task], includeClosed: true, query: "polling")
        #expect(found.count == 2)
        #expect(TechDebt.items(issues: [issue], tasks: [task], query: "editor").isEmpty)
    }

    @Test func kindsHaveLabels() {
        #expect(DebtKind.issue.displayName == "Issue")
        #expect(DebtKind.task.displayName == "Task")
    }
}
