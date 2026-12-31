import Foundation
import SwiftData
import Testing
@testable import Core

/// Helix's BuildStatusTests (stage moves and gates), carried over, plus NorthTrace's additions.
struct BuildPlanStageTests {

    private func makePlan(complete: Bool = true) -> BuildPlan {
        let plan = BuildPlan(title: "Release tracking")
        if complete {
            plan.what = "Releases"
            plan.why = "Track App Store"
            plan.doneWhen = "- Works"
        }
        return plan
    }

    @Test func ideaToShapingToBuildingToHardeningToShipped() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let plan = makePlan()
        container.mainContext.insert(plan)
        plan.statusRawValue = BuildStatus.idea.rawValue

        plan.startShaping()
        #expect(plan.status == .shaping)
        #expect(plan.startBuilding())
        #expect(plan.status == .building)
        plan.harden()
        #expect(plan.status == .hardening)
        let shipDay = Date(timeIntervalSince1970: 50_000)
        #expect(plan.ship(at: shipDay))
        #expect(plan.status == .shipped && plan.shippedAt == shipDay)
        plan.reopen()
        #expect(plan.status == .building && plan.shippedAt == nil)
    }

    @Test func cantStartBuildingOrShipWithRequiredSectionsEmpty() {
        let plan = makePlan(complete: false)
        #expect(!plan.startBuilding())
        #expect(plan.status == .shaping)
        plan.statusRawValue = BuildStatus.building.rawValue
        #expect(!plan.ship())
    }

    @Test func shipsOnlyFromBuildingOrHardening() {
        let plan = makePlan()
        #expect(!plan.ship())          // still Shaping
        plan.statusRawValue = BuildStatus.paused.rawValue
        #expect(!plan.ship())
    }

    @Test func pauseFromHardeningAndResumeToBuilding() {
        let plan = makePlan()
        plan.statusRawValue = BuildStatus.hardening.rawValue
        plan.pause()
        #expect(plan.status == .paused)
        #expect(plan.startBuilding())
        #expect(plan.status == .building)
    }

    /// Helix matched checklist tasks by title; a renamed check was added again, and a task
    /// someone wrote with the same title stopped the real check being added.
    @Test func hardeningAddsEachCheckOnceByItsKey() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let plan = makePlan()
        context.insert(plan)
        plan.statusRawValue = BuildStatus.building.rawValue
        let lookalike = DevTask(title: "All tests pass")
        context.insert(lookalike)
        plan.addTask(lookalike)

        plan.harden()
        let checks = (plan.tasks ?? []).compactMap(\.hardeningCheck)
        #expect(Set(checks) == Set(HardeningCheck.allCases))
        #expect(checks.count == HardeningCheck.allCases.count)
        #expect(lookalike.hardeningCheck == nil)

        (plan.tasks ?? []).first { $0.hardeningCheck == .contrast }?.title = "Contrast (WCAG AA)"
        plan.statusRawValue = BuildStatus.building.rawValue
        plan.harden()
        #expect((plan.tasks ?? []).count == HardeningCheck.allCases.count + 1)
        #expect((plan.tasks ?? []).allSatisfy { $0.buildPlan === plan })
    }

    @Test func hardeningProgressCountsOnlyLiveChecks() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let plan = makePlan()
        context.insert(plan)
        #expect(plan.hardeningProgress == nil)

        plan.statusRawValue = BuildStatus.building.rawValue
        plan.harden()
        let extra = DevTask(title: "Extra")
        context.insert(extra)
        plan.addTask(extra)
        extra.complete()
        (plan.tasks ?? []).first { $0.hardeningCheck == .allTestsPass }?.complete()
        (plan.tasks ?? []).first { $0.hardeningCheck == .performance }?.moveToTrash()

        let progress = try #require(plan.hardeningProgress)
        #expect(progress.done == 1)
        #expect(progress.total == HardeningCheck.allCases.count - 1)
    }
}

struct BuildPlanProgressTests {

    /// Helix counted Open questions as required in progress but not in the gate.
    @Test func openQuestionsAreNotRequired() {
        let plan = BuildPlan(title: "x")
        plan.what = "a"; plan.why = "b"; plan.doneWhen = "c"
        #expect(plan.isMinimallyComplete)
        #expect(plan.missingRequiredSections.isEmpty)
        #expect(plan.emptySections.contains(.openQuestions))
        #expect(plan.progress == 1)
    }

    @Test func progressWeighsSectionsAndLiveTasks() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let plan = BuildPlan(title: "x")
        plan.what = "a"; plan.why = "b"; plan.doneWhen = "c"
        context.insert(plan)
        let done = DevTask(title: "done")
        let open = DevTask(title: "open")
        let trashed = DevTask(title: "trashed")
        for task in [done, open, trashed] {
            context.insert(task)
            plan.addTask(task)
        }
        done.complete()
        trashed.moveToTrash()
        #expect(plan.progress == 0.30 + 0.70 * 0.5)
        #expect(plan.openTaskCount == 1)
    }

    /// Two devices can each set the other plan as parent; progress must not recurse forever.
    @Test func rolledUpProgressSurvivesALoopFromSync() {
        let a = BuildPlan(title: "A")
        let b = BuildPlan(title: "B")
        #expect(a.setParent(b))
        #expect(!b.setParent(a))            // refused locally
        // Simulate the loop a sync conflict could create (A under B on one Mac, B under A on
        // another), bypassing the guard:
        b.parent = a
        a.children.append(b)
        b.children.append(a)
        // Both return instead of looping forever. In a loop, A really is above itself.
        #expect((0...1).contains(a.rolledUpProgress))
        #expect(a.isDescendant(of: a))
    }

    @Test func shipTargetIsAFactForTheScreenToWord() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 15, hour: 12)))
        let plan = BuildPlan(title: "x")
        func target(daysFromNow days: Int) -> BuildPlan.ShipTarget? {
            plan.targetShipDate = calendar.date(byAdding: .day, value: days, to: now)
            return plan.shipTarget(now: now, calendar: calendar)
        }
        #expect(target(daysFromNow: -3) == .overdue(days: 3))
        #expect(target(daysFromNow: 0) == .today)
        #expect(target(daysFromNow: 1) == .tomorrow)
        #expect(target(daysFromNow: 4) == .inDays(4))
        #expect(plan.isOverdue(now: now, calendar: calendar) == false)
        plan.targetShipDate = calendar.date(byAdding: .day, value: -1, to: now)
        #expect(plan.isOverdue(now: now, calendar: calendar))
    }

    @Test func searchCoversTitleSectionsAndLearnings() {
        let plan = BuildPlan(title: "Sync")
        plan.learnings = "CloudKit needs optional lists"
        #expect(plan.matches(query: "cloudkit"))
        #expect(plan.matches(query: "SYNC"))
        #expect(!plan.matches(query: "editor"))
    }
}

struct BuildPlanLinkTests {

    @Test func linksSetBothSides() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let plan = BuildPlan(title: "Plan")
        let note = Note(title: "Research")
        let constitution = Constitution(name: "Swift")
        let project = Project(title: "App")
        context.insert(plan)
        context.insert(note)
        context.insert(constitution)
        context.insert(project)

        plan.link(note)
        plan.follow(constitution)
        plan.assign(to: project)
        try context.save()
        #expect(note.linkedPlans?.count == 1 && constitution.plans?.count == 1 && project.buildPlans?.count == 1)

        plan.unlink(note)
        plan.follow(nil)
        #expect(note.linkedPlans?.isEmpty == true && constitution.plans?.isEmpty == true)
    }

    /// Container rule: Restore brings back only the tasks that went with the plan.
    @Test func trashAndRestoreWithTasks() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let plan = BuildPlan(title: "Plan")
        let live = DevTask(title: "live")
        let earlier = DevTask(title: "deleted earlier")
        context.insert(plan)
        [live, earlier].forEach(context.insert)
        plan.addTask(live)
        plan.addTask(earlier)
        earlier.moveToTrash(at: Date(timeIntervalSince1970: 1))

        plan.moveToTrashWithContents(at: Date(timeIntervalSince1970: 2))
        plan.restoreFromTrash()
        #expect(!plan.isInTrash && !live.isInTrash && earlier.isInTrash)
    }

    /// Purging a plan unlinks its tasks; purging a project unlinks its plans.
    @Test func purgesUnlink() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "App")
        let plan = BuildPlan(title: "Plan")
        let task = DevTask(title: "t")
        context.insert(project)
        context.insert(plan)
        context.insert(task)
        plan.assign(to: project)
        plan.addTask(task)
        try context.save()

        context.delete(project)
        try context.save()
        #expect(plan.project == nil)
        context.delete(plan)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<DevTask>()) == 1)
    }
}
