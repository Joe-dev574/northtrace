import Foundation
import Testing
@testable import Core

struct IssueLogTests {

    @Test func startsOpenAtMediumSeverity() {
        let issue = IssueLog(title: "Crash on launch")
        #expect(issue.status == .open)
        #expect(issue.severity == .medium)
        #expect(issue.resolvedAt == nil)
    }

    @Test func resolvingStampsTheDateAndReopeningClearsIt() {
        let issue = IssueLog(title: "x")
        let resolvedAt = Date(timeIntervalSince1970: 1_000)
        issue.resolve(with: "Fixed the race", at: resolvedAt)
        #expect(issue.status == .resolved)
        #expect(issue.resolvedAt == resolvedAt)
        #expect(issue.resolution == "Fixed the race")

        issue.setStatus(.investigating)
        #expect(issue.resolvedAt == nil)
        #expect(issue.resolution == "Fixed the race")
    }

    /// Helix's connector re-dated an issue that was already resolved.
    @Test func resolvingAgainKeepsTheOriginalDate() {
        let issue = IssueLog(title: "x")
        let first = Date(timeIntervalSince1970: 1_000)
        issue.resolve(with: "First", at: first)
        issue.resolve(with: "Better wording", at: Date(timeIntervalSince1970: 9_000))
        #expect(issue.resolvedAt == first)
        #expect(issue.resolution == "Better wording")
    }

    @Test func resolvingWithoutTextKeepsTheResolution() {
        let issue = IssueLog(title: "x")
        issue.resolution = "Written earlier"
        issue.resolve()
        #expect(issue.resolution == "Written earlier")
    }

    @Test func daysOpenCountsCalendarDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let created = Date(timeIntervalSince1970: 23 * 3_600)  // 23:00 on day 0
        let issue = IssueLog(title: "x", createdAt: created)
        #expect(issue.daysOpen(now: created.addingTimeInterval(2 * 3_600), calendar: calendar) == 1)
        #expect(issue.daysOpen(now: created.addingTimeInterval(10 * 86_400), calendar: calendar) == 10)

        issue.resolve(at: created.addingTimeInterval(3 * 86_400))
        #expect(issue.daysOpen(now: created.addingTimeInterval(30 * 86_400), calendar: calendar) == 3)
    }

    @Test func sortsBySeverityThenNewest() {
        let old = IssueLog(title: "old high", severity: .high, createdAt: Date(timeIntervalSince1970: 1))
        let new = IssueLog(title: "new high", severity: .high, createdAt: Date(timeIntervalSince1970: 2))
        let critical = IssueLog(title: "critical", severity: .critical, createdAt: Date(timeIntervalSince1970: 0))
        let low = IssueLog(title: "low", severity: .low, createdAt: Date(timeIntervalSince1970: 3))
        let sorted = [low, old, critical, new].sorted(by: IssueLog.severityThenNewest)
        #expect(sorted.map(\.title) == ["critical", "new high", "old high", "low"])
    }

    @Test func searchCoversTitleNotesAndResolution() {
        let issue = IssueLog(title: "Sync stalls", notes: "Seen after CloudKit reset")
        issue.resolve(with: "Retry with backoff")
        #expect(issue.matches(query: "cloudkit"))
        #expect(issue.matches(query: "BACKOFF"))
        #expect(issue.matches(query: "  "))
        #expect(!issue.matches(query: "editor"))
        // Every word, in any order, ignoring accents (journal #527).
        #expect(issue.matches(query: "reset stalls"))
        #expect(!issue.matches(query: "reset editor"))
        let café = IssueLog(title: "Café menu crash")
        #expect(café.matches(query: "cafe crash"))
    }
}

struct IssueLogLinkTests {

    @Test func linksSetBothSidesAndMove() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let issue = IssueLog(title: "x")
        let first = BuildPlan(title: "First")
        let second = BuildPlan(title: "Second")
        let decision = Decision(title: "Use a lock")
        let project = Project(title: "App")
        [first, second].forEach(context.insert)
        context.insert(issue)
        context.insert(decision)
        context.insert(project)

        issue.link(to: first)
        issue.link(to: second)
        issue.link(decision: decision)
        issue.assign(to: project)
        try context.save()

        #expect(issue.plan === second)
        #expect(first.issues?.isEmpty == true)
        #expect(second.issues?.count == 1)
        #expect(decision.resolvedIssues?.first === issue)
        #expect(project.issues?.first === issue)

        issue.link(decision: nil)
        #expect(decision.resolvedIssues?.isEmpty == true)
    }

    @Test func belongsToItsProjectDirectlyOrThroughAPlan() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "App")
        let other = Project(title: "Other")
        let plan = BuildPlan(title: "v1")
        let direct = IssueLog(title: "direct")
        let viaPlan = IssueLog(title: "via plan")
        [project, other].forEach(context.insert)
        context.insert(plan)
        [direct, viaPlan].forEach(context.insert)
        plan.assign(to: project)
        direct.assign(to: project)
        viaPlan.link(to: plan)

        #expect(direct.belongs(to: project))
        #expect(viaPlan.belongs(to: project))
        #expect(!viaPlan.belongs(to: other))
    }

    @Test func openIssuesSkipResolvedAndTrashed() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let plan = BuildPlan(title: "v1")
        context.insert(plan)
        let open = IssueLog(title: "open")
        let investigating = IssueLog(title: "investigating")
        let resolved = IssueLog(title: "resolved")
        let trashed = IssueLog(title: "trashed")
        for issue in [open, investigating, resolved, trashed] {
            context.insert(issue)
            issue.link(to: plan)
        }
        investigating.setStatus(.investigating)
        resolved.resolve()
        trashed.moveToTrash()

        #expect(Set(plan.openIssues.map(\.title)) == ["open", "investigating"])
    }
}
