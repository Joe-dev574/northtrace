import Foundation
import SwiftData
import Testing
@testable import Core

@MainActor
struct IssueListingTests {

    @Test func groupsByStatusMostSevereFirstAndHidesResolvedAndTrash() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let low = try #require(IssueLog.makeNew(titled: "Typo", severity: .low, context: context))
        let critical = try #require(IssueLog.makeNew(titled: "Crash", severity: .critical, context: context))
        let looking = try #require(IssueLog.makeNew(titled: "Slow sync", context: context))
        let fixed = try #require(IssueLog.makeNew(titled: "Old bug", context: context))
        let trashed = try #require(IssueLog.makeNew(titled: "Gone", context: context))
        looking.setStatus(.investigating)
        fixed.resolve()
        trashed.moveToTrash()

        let groups = IssueListing.groups([low, critical, looking, fixed, trashed], filter: .init())
        #expect(groups.open.map(\.title) == ["Crash", "Typo"])
        #expect(groups.investigating.map(\.title) == ["Slow sync"])
        #expect(groups.resolved.isEmpty)
        #expect(IssueListing.groups([fixed], filter: .init(showsResolved: true)).resolved.map(\.title) == ["Old bug"])
    }

    @Test func filtersByProjectTechDebtAndEveryWord() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = try #require(Project.makeNew(titled: "App", context: context))
        let plan = BuildPlan(title: "Sync")
        context.insert(plan)
        plan.assign(to: project)
        let direct = try #require(IssueLog.makeNew(titled: "Crash on launch", project: project, context: context))
        let viaPlan = try #require(IssueLog.makeNew(titled: "Slow café list", isTechDebt: true, context: context))
        viaPlan.link(to: plan)
        let elsewhere = try #require(IssueLog.makeNew(titled: "Other app", context: context))

        let all = [direct, viaPlan, elsewhere]
        #expect(IssueListing.groups(all, filter: .init(projectID: project.id)).open.count == 2)
        #expect(IssueListing.groups(all, filter: .init(techDebtOnly: true)).open.map(\.title) == ["Slow café list"])
        #expect(IssueListing.groups(all, filter: .init(query: "list cafe")).open.map(\.title) == ["Slow café list"])
    }

    @Test func editsStampTheIssueOnceAndBlankTitlesMakeNothing() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        #expect(IssueLog.makeNew(titled: "  ", context: context) == nil)
        let issue = try #require(IssueLog.makeNew(titled: "Crash", context: context))
        let earlier = Date(timeIntervalSince1970: 1_000), later = Date(timeIntervalSince1970: 2_000)
        issue.updatedAt = earlier
        issue.setNotes("Seen on launch", at: later)
        #expect(issue.updatedAt == later)
        issue.updatedAt = earlier
        issue.setNotes("Seen on launch", at: later)       // unchanged: no stamp
        #expect(issue.updatedAt == earlier)
        issue.setTechDebt(true, at: later)
        issue.rename(to: "Crash on launch", at: later)
        issue.setResolution("Fixed the race", at: later)
        #expect(issue.isTechDebt && issue.title == "Crash on launch" && issue.resolution == "Fixed the race")
    }
}
