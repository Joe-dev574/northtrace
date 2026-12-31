import Foundation
import SwiftData
import Testing
@testable import Core

/// The lists behind Dev Home's cards and its search (file 97).
struct DevHomeTests {

    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try CoreSchema.makeInMemoryContainer()
    }

    @Test func activePlansAreBuildingOrHardeningAndLive() {
        let building = BuildPlan(title: "Building", status: .building)
        let hardening = BuildPlan(title: "Hardening", status: .hardening)
        let shaping = BuildPlan(title: "Shaping", status: .shaping)
        let gone = BuildPlan(title: "Gone", status: .building)
        [building, hardening, shaping, gone].forEach(context.insert)
        gone.moveToTrash()
        #expect(Set(DevHome.activePlans([building, hardening, shaping, gone]).map(\.title)) == ["Building", "Hardening"])
    }

    @Test func oneReleaseInProgressPerProject() throws {
        let app = try #require(Project.makeNew(titled: "NorthTrace", context: context))
        let older = try #require(Release.makeNew(version: "1.0", kind: .firstRelease, project: app, context: context))
        let newer = try #require(Release.makeNew(version: "1.1", kind: .update, project: app, context: context))
        let shipped = try #require(Release.makeNew(version: "0.9", kind: .firstRelease, project: app, context: context))
        shipped.markReleased()
        let loose = try #require(Release.makeNew(version: "2.0", kind: .firstRelease, context: context))
        let inProgress = DevHome.releasesInProgress([older, newer, shipped, loose])
        #expect(inProgress.map(\.version) == ["2.0", "1.1"])
        #expect(DevHome.recentlyReleased([older, newer, shipped, loose]).map(\.version) == ["0.9"])
    }

    @Test func openIssuesMostSevereThenOldest() throws {
        let low = try #require(IssueLog.makeNew(titled: "Typo", severity: .low, context: context))
        let critical = try #require(IssueLog.makeNew(titled: "Crash", severity: .critical, context: context))
        let resolved = try #require(IssueLog.makeNew(titled: "Fixed", severity: .critical, context: context))
        resolved.resolve()
        #expect(DevHome.openIssues([low, critical, resolved]).map(\.title) == ["Crash", "Typo"])
    }

    @Test func onlyDecisionsInEffectAreRecent() throws {
        let kept = try #require(Decision.makeNew(titled: "Use SwiftData", context: context))
        let withdrawn = try #require(Decision.makeNew(titled: "Use Core Data", context: context))
        withdrawn.withdraw()
        #expect(DevHome.decisionsInEffect([kept, withdrawn]).map(\.title) == ["Use SwiftData"])
    }

    @Test func learningsNeedWords() {
        let wrote = BuildPlan(title: "Wrote", status: .shipped)
        wrote.setLearnings("Ship smaller")
        let blank = BuildPlan(title: "Blank", status: .shipped)
        blank.setLearnings("   ")
        [wrote, blank].forEach(context.insert)
        #expect(DevHome.plansWithLearnings([wrote, blank]).map(\.title) == ["Wrote"])
    }

    @Test func debtAgesAreCountedInCalendarDays() throws {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date(timeIntervalSince1970: 100 * 86_400)
        func issue(daysAgo: Int) throws -> IssueLog {
            let issue = try #require(IssueLog.makeNew(titled: "Debt", isTechDebt: true, context: context))
            issue.createdAt = now.addingTimeInterval(-Double(daysAgo) * 86_400)
            return issue
        }
        let items: [any DebtSurfaceable] = [try issue(daysAgo: 1), try issue(daysAgo: 6), try issue(daysAgo: 7),
                                            try issue(daysAgo: 29), try issue(daysAgo: 30)]
        #expect(DevHome.debtAges(items, now: now, calendar: calendar) == DevHome.DebtAges(fresh: 2, aging: 2, stale: 1))
    }

    @Test func searchMatchesEveryWordAndSkipsTheTrash() throws {
        let plan = BuildPlan(title: "Sync engine", status: .building)
        let gone = BuildPlan(title: "Sync draft", status: .idea)
        [plan, gone].forEach(context.insert)
        gone.moveToTrash()
        let issue = try #require(IssueLog.makeNew(titled: "Sync crash on launch", context: context))
        let results = DevHome.search("sync crash", plans: [plan, gone], issues: [issue], decisions: [], releases: [])
        #expect(results.plans.isEmpty)
        #expect(results.issues.map(\.title) == ["Sync crash on launch"])
        #expect(DevHome.search("sync", plans: [plan, gone], issues: [], decisions: [], releases: []).plans.map(\.title) == ["Sync engine"])
        #expect(DevHome.search("  ", plans: [plan], issues: [issue], decisions: [], releases: []).isEmpty)
    }

    @Test func emptyMeansNothingOutsideTheTrash() {
        let gone = BuildPlan(title: "Gone")
        context.insert(gone)
        gone.moveToTrash()
        #expect(DevHome.isEmpty(plans: [gone], issues: [], decisions: [], releases: []))
    }
}
