import Foundation
import SwiftData
import Testing
@testable import Core

/// The plans list (file 92): groups, filters, search and making a plan.
struct PlanListingTests {

    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try CoreSchema.makeInMemoryContainer()
    }

    @discardableResult
    private func plan(_ title: String, _ status: BuildStatus, created: TimeInterval = 0) -> BuildPlan {
        let plan = BuildPlan(title: title, status: status)
        plan.createdAt = Date(timeIntervalSince1970: created)
        context.insert(plan)
        return plan
    }

    @Test func groupsFollowTheStageOrderAndSkipEmptyOnes() throws {
        plan("Ship", .shipped)
        plan("Build", .building)
        plan("Harden", .hardening)
        plan("Idea", .idea)
        let groups = PlanListing.groups(try context.fetch(FetchDescriptor<BuildPlan>()), filter: .init())
        #expect(groups.map(\.status) == [.hardening, .building, .idea, .shipped])
    }

    @Test func newestFirstAndTheTrashLeftOut() {
        let older = plan("Older", .building, created: 1)
        let newer = plan("Newer", .building, created: 2)
        let trashed = plan("Gone", .building, created: 3)
        trashed.moveToTrash()
        let groups = PlanListing.groups([older, newer, trashed], filter: .init())
        #expect(groups.first?.plans.map(\.title) == ["Newer", "Older"])
    }

    @Test func projectAndStageNarrowTheList() throws {
        let project = try #require(Project.makeNew(titled: "NorthTrace", context: context))
        let inProject = plan("In", .building)
        inProject.assign(to: project)
        let loose = plan("Loose", .shaping)
        let all = [inProject, loose]
        #expect(PlanListing.groups(all, filter: .init(project: .project(project.id))).flatMap(\.plans).map(\.title) == ["In"])
        #expect(PlanListing.groups(all, filter: .init(project: .none)).flatMap(\.plans).map(\.title) == ["Loose"])
        #expect(PlanListing.groups(all, filter: .init(stage: .shaping)).flatMap(\.plans).map(\.title) == ["Loose"])
    }

    @Test func searchMatchesEveryWordInAnySection() {
        let sync = plan("Sync", .building)
        sync.setText("Offline café support", of: .why)
        let other = plan("Themes", .building)
        let found = PlanListing.groups([sync, other], filter: .init(query: "cafe offline")).flatMap(\.plans)
        #expect(found.map(\.title) == ["Sync"])
    }

    @Test func aNewPlanTakesTheTemplatesStarterTextButNotItsHints() throws {
        let project = try #require(Project.makeNew(titled: "NorthTrace", context: context))
        let made = try #require(BuildPlan.makeNew(titled: "  Sync v2 ", what: "Two Macs agree", template: .feature,
                                                  project: project, context: context))
        #expect(made.title == "Sync v2")
        #expect(made.status == .shaping)
        #expect(made.what == "Two Macs agree")
        #expect(made.why.isEmpty)
        #expect(!made.doneWhen.isEmpty)
        #expect(made.template == .feature)
        #expect(made.project === project)
        #expect(BuildPlan.makeNew(titled: " ", context: context) == nil)
    }
}
