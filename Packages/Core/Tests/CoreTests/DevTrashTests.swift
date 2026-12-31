import Foundation
import SwiftData
import Testing
@testable import Core

/// Moving Dev items to the Trash, putting them back and deleting them now (file 96).
struct DevTrashTests {

    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try CoreSchema.makeInMemoryContainer()
    }

    @Test func aPlanGoesWithItsLiveTasksAndComesBackWithThem() throws {
        let plan = BuildPlan(title: "Sync", status: .building)
        context.insert(plan)
        let kept = try #require(plan.makeTask(titled: "Model", context: context))
        let alone = try #require(plan.makeTask(titled: "Old idea", context: context))
        alone.moveToTrash(at: Date(timeIntervalSince1970: 1))

        #expect(DevTrashSummary(plan) == .plan(tasks: 1))
        DevTrash.moveToTrash(plan)
        #expect(plan.isInTrash && kept.isInTrash)
        #expect(kept.wentToTrashWithContainer)
        #expect(!alone.wentToTrashWithContainer)
        #expect(plan.trashedContents.count == 1)

        TrashRestore.restore(plan)
        #expect(!plan.isInTrash && !kept.isInTrash)
        #expect(alone.isInTrash)
    }

    @Test func deleteNowTakesThePlansTasksToo() throws {
        let plan = BuildPlan(title: "Sync", status: .building)
        context.insert(plan)
        _ = plan.makeTask(titled: "Model", context: context)
        DevTrash.moveToTrash(plan)
        try context.save()
        TrashPurge.deleteNow(plan, in: context)
        try context.save()
        #expect(try context.fetch(FetchDescriptor<BuildPlan>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<DevTask>()).isEmpty)
    }

    @Test func summariesCountOnlyLiveItems() throws {
        let decision = try #require(Decision.makeNew(titled: "Use SwiftData", context: context))
        let live = try #require(IssueLog.makeNew(titled: "Crash", context: context))
        let gone = try #require(IssueLog.makeNew(titled: "Typo", context: context))
        live.link(decision: decision)
        gone.link(decision: decision)
        gone.moveToTrash()
        #expect(DevTrashSummary(decision) == .decision(resolvedIssues: 1))
        #expect(DevTrashSummary(live) == .issue)

        let release = try #require(Release.makeNew(version: "1.0", kind: .hotfix, context: context))
        release.recordSubmission()
        let items = release.checklistProgress.total
        #expect(DevTrashSummary(release) == .release(checklistItems: items, reviews: 1))

        let note = Note(title: "Not Dev")
        context.insert(note)
        #expect(DevTrashSummary(note) == nil)
    }

    @Test func anIssueOrDecisionGoesAlone() throws {
        let decision = try #require(Decision.makeNew(titled: "Use SwiftData", context: context))
        let issue = try #require(IssueLog.makeNew(titled: "Crash", context: context))
        issue.link(decision: decision)
        DevTrash.moveToTrash(decision)
        #expect(decision.isInTrash)
        #expect(!issue.isInTrash)
        #expect(issue.decision === decision)
    }
}
