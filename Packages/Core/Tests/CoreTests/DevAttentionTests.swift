import Foundation
import SwiftData
import Testing
@testable import Core

struct DevAttentionTests {

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// Noon on day 100, so "today" and "yesterday" are unambiguous in UTC.
    private let now = Date(timeIntervalSince1970: 100 * 86_400 + 12 * 3_600)

    private func completePlan(_ title: String, status: BuildStatus, in context: ModelContext) -> BuildPlan {
        let plan = BuildPlan(title: title, status: status)
        plan.what = "x"
        plan.why = "y"
        plan.doneWhen = "- done"
        context.insert(plan)
        return plan
    }

    @Test func pipelineCountsEachStageAndRecentShipsOnly() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        _ = completePlan("a", status: .idea, in: context)
        _ = completePlan("b", status: .shaping, in: context)
        _ = completePlan("c", status: .building, in: context)
        _ = completePlan("d", status: .building, in: context)
        _ = completePlan("e", status: .hardening, in: context)
        let recent = completePlan("f", status: .building, in: context)
        recent.ship(at: now.addingTimeInterval(-5 * 86_400))
        let old = completePlan("g", status: .building, in: context)
        old.ship(at: now.addingTimeInterval(-60 * 86_400))
        _ = completePlan("h", status: .paused, in: context)
        completePlan("trashed", status: .building, in: context).moveToTrash()

        let plans = try context.fetch(FetchDescriptor<BuildPlan>())
        let counts = DevPipeline.counts(plans: plans, now: now, calendar: utc)
        #expect(counts.map(\.stage) == [.idea, .shaping, .building, .hardening, .shipped])
        #expect(counts.map(\.count) == [1, 1, 2, 1, 1])
    }

    @Test func rankingRejectionCriticalHighOverdueReadyCappedAtSix() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext

        let ready = completePlan("Ready", status: .hardening, in: context)
        let late = completePlan("Late", status: .building, in: context)
        late.targetShipDate = now.addingTimeInterval(-86_400)
        let shaping = completePlan("Shaping", status: .shaping, in: context)

        let high = IssueLog(title: "High one", severity: .high)
        let critical = IssueLog(title: "Critical one", severity: .critical)
        let medium = IssueLog(title: "Medium one", severity: .medium)
        let resolved = IssueLog(title: "Fixed", severity: .critical)
        resolved.resolve()
        [high, critical, medium, resolved].forEach(context.insert)

        let rejected = Release(version: "1.0")
        context.insert(rejected)
        let submission = rejected.recordSubmission()
        submission.guidelines = "2.1"
        submission.decide(.rejected)
        let released = Release(version: "0.9")
        context.insert(released)
        released.recordSubmission().decide(.rejected)
        released.markReleased()

        let items = DevAttentionItem.items(
            plans: [ready, late, shaping], issues: [high, critical, medium, resolved],
            releases: [rejected, released], now: now, calendar: utc
        )
        // Medium and resolved issues, the released version and the Shaping plan are left out.
        #expect(items.map(\.reason) == [.rejected, .criticalIssue, .highIssue, .overdue, .readyToShip])
        #expect(items.first?.detail == .rejected(guidelines: ["2.1"]))
        #expect(items.last?.name == "Ready")

        let many = (0..<10).map { index -> IssueLog in
            let issue = IssueLog(title: "Crit \(index)", severity: .critical)
            context.insert(issue)
            return issue
        }
        #expect(DevAttentionItem.items(plans: [], issues: many, releases: [], now: now, calendar: utc).count == DevAttentionItem.limit)
    }

    /// Helix flagged a Building plan with nothing open as "ready to ship", while its own next
    /// step said Move to Hardening.
    @Test func aClearBuildingPlanIsNotReadyToShip() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let building = completePlan("Building", status: .building, in: context)
        #expect(building.nextAction?.kind == .change(.moveToHardening))
        #expect(DevAttentionItem.items(plans: [building], issues: [], releases: [], now: now, calendar: utc).isEmpty)
    }

    /// Helix compared instants, so a target of today became "past its target date" mid-day.
    @Test func dueTodayIsNotOverdue() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let plan = completePlan("Today", status: .building, in: context)
        plan.targetShipDate = now.addingTimeInterval(-3 * 3_600)   // earlier today
        let release = Release(version: "2.0", targetDate: now.addingTimeInterval(-3 * 3_600))
        context.insert(release)

        #expect(DevAttentionItem.items(plans: [plan], issues: [], releases: [release], now: now, calendar: utc).isEmpty)

        plan.targetShipDate = now.addingTimeInterval(-2 * 86_400)
        let items = DevAttentionItem.items(plans: [plan], issues: [], releases: [], now: now, calendar: utc)
        guard case .overdue(let days, _, let stage)? = items.first?.detail else {
            Issue.record("Expected an overdue item")
            return
        }
        #expect(days == 2)
        #expect(stage == .building)
    }

    @Test func trashedItemsAreLeftOut() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let issue = IssueLog(title: "Gone", severity: .critical)
        context.insert(issue)
        issue.moveToTrash()
        let plan = completePlan("Gone", status: .hardening, in: context)
        plan.moveToTrash()
        #expect(DevAttentionItem.items(plans: [plan], issues: [issue], releases: [], now: now, calendar: utc).isEmpty)
    }

    @Test func aReleaseIsNamedByProjectAndVersion() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "PulseAnvil")
        let release = Release(version: "1.2")
        context.insert(project)
        context.insert(release)
        release.assign(to: project)
        release.recordSubmission().decide(.rejected)

        let item = try #require(DevAttentionItem.items(plans: [], issues: [], releases: [release], now: now, calendar: utc).first)
        #expect(item.name == "PulseAnvil 1.2")
        #expect(item.detail == .rejected(guidelines: []))
    }
}
