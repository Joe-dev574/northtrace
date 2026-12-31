import Foundation
import SwiftData
import Testing
@testable import Core

/// Phases are a Build Plan's blueprint (decision F46BF1A1): each has a spec and a checkpoint.
struct PlanPhaseTests {

    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try CoreSchema.makeInMemoryContainer()
    }

    /// A Building plan with its sections written and two phases.
    private func planWithPhases(specced: Bool = true) -> (BuildPlan, PlanPhase, PlanPhase) {
        let plan = BuildPlan(title: "Sync", status: .building)
        plan.what = "W"
        plan.why = "Y"
        plan.doneWhen = "D"
        context.insert(plan)
        let first = PlanPhase(title: "Model", goal: specced ? "The data model" : "", doneWhen: specced ? "- Tests pass" : "")
        let second = PlanPhase(title: "Screens", goal: specced ? "The screens" : "", doneWhen: specced ? "- Every theme checked" : "")
        plan.addPhase(first)
        plan.addPhase(second)
        return (plan, first, second)
    }

    @Test func storedValuesNeverChange() {
        #expect(PhaseStatus.allCases.map(\.rawValue) == ["upcoming", "current", "done"])
    }

    @Test func phasesRunInOrderAndNumberThemselves() {
        let (plan, first, second) = planWithPhases()
        #expect(plan.sortedPhases.map(\.title) == ["Model", "Screens"])
        #expect(first.number == 1)
        #expect(second.number == 2)
        #expect(first.status == .upcoming)
    }

    @Test func aPhaseNeedsItsSpecBeforeItStarts() {
        let (plan, first, _) = planWithPhases(specced: false)
        #expect(plan.startBlock(for: first) == .missingSpec)
        #expect(!plan.startPhase(first))
        first.goal = "The data model"
        first.doneWhen = "- Tests pass"
        #expect(plan.startPhase(first))
        #expect(first.status == .current)
        #expect(first.startedAt != nil)
    }

    @Test func phasesStartOneAtATimeAndInOrder() {
        let (plan, first, second) = planWithPhases()
        #expect(plan.startBlock(for: second) == .earlierPhaseNotDone)
        plan.startPhase(first)
        #expect(plan.startBlock(for: second) == .anotherPhaseIsCurrent)
        #expect(plan.startBlock(for: first) == .notUpcoming)
    }

    @Test func theCheckpointNeedsTickedCriteriaAndFinishedTasks() {
        let (plan, first, _) = planWithPhases()
        first.doneWhen = "- [x] Model written\n- Tests pass"
        let task = DevTask(title: "Write tests")
        context.insert(task)
        first.addTask(task)
        plan.startPhase(first)

        #expect(first.checkpoint == .init(hasSpec: true, openCriteria: 1, openTasks: 1))
        #expect(!plan.completePhase(first))

        first.doneWhen = "- [x] Model written\n- [x] Tests pass"
        task.complete()
        #expect(first.checkpoint.isClear)
        #expect(plan.completePhase(first))
        #expect(first.status == .done)
        #expect(first.completedAt != nil)
    }

    @Test func aTaskAddedToAPhaseJoinsThePlanAndCanMove() {
        let (plan, first, second) = planWithPhases()
        let task = DevTask(title: "Shared")
        context.insert(task)
        first.addTask(task)
        #expect(task.buildPlan === plan)
        second.addTask(task)
        #expect(first.tasks?.isEmpty == true)
        #expect(task.phase === second)
        second.removeTask(task)
        #expect(task.phase == nil)
        #expect(task.buildPlan === plan)
    }

    @Test func aDonePhaseCanBeReopenedWhenNothingElseIsCurrent() {
        let (plan, first, second) = planWithPhases()
        first.doneWhen = "- [x] Tests pass"
        plan.startPhase(first)
        plan.completePhase(first)
        plan.startPhase(second)
        #expect(!plan.reopenPhase(first))
        second.doneWhen = "- [x] Every theme checked"
        plan.completePhase(second)
        #expect(plan.reopenPhase(first))
        #expect(first.status == .current)
    }

    @Test func aPlanCantHardenOrShipUntilEveryPhaseIsDone() {
        let (plan, first, second) = planWithPhases()
        #expect(!plan.harden())
        #expect(!plan.ship())
        for phase in [first, second] {
            phase.doneWhen = "- [x] Done"
            plan.startPhase(phase)
            plan.completePhase(phase)
        }
        #expect(plan.phasesComplete)
        #expect(plan.harden())
        #expect(plan.status == .hardening)
    }

    @Test func theNextButtonWalksThePhases() {
        let (plan, first, _) = planWithPhases(specced: false)
        #expect(plan.nextAction == .init(label: .writePhaseSpec(number: 1), kind: .go(.phase(first.id))))

        first.goal = "The data model"
        first.doneWhen = "- Tests pass"
        #expect(plan.nextAction == .init(label: .startPhase(number: 1), kind: .change(.startPhase(first.id))))

        #expect(plan.performStageChange(plan.nextAction ?? .init(label: .shipIt, kind: .shipIt), undoManager: nil))
        #expect(plan.nextAction == .init(label: .finishPhase(number: 1), kind: .go(.phase(first.id))))

        first.doneWhen = "- [x] Tests pass"
        #expect(plan.nextAction == .init(label: .completePhase(number: 1), kind: .change(.completePhase(first.id))))
        #expect(plan.performStageChange(plan.nextAction ?? .init(label: .shipIt, kind: .shipIt), undoManager: nil))
        #expect(plan.nextAction?.label == .writePhaseSpec(number: 2))
    }

    @Test func withEveryPhaseDoneTheNextStepIsHardening() {
        let (plan, first, second) = planWithPhases()
        for phase in [first, second] {
            phase.doneWhen = "- [x] Done"
            plan.startPhase(phase)
            plan.completePhase(phase)
        }
        #expect(plan.nextAction?.kind == .change(.moveToHardening))
    }

    @Test func shipReadinessCountsUnfinishedPhases() {
        let (plan, _, _) = planWithPhases()
        let readiness = ShipReadiness(plan: plan)
        #expect(readiness.unfinishedPhases == ["Model", "Screens"])
        #expect(!readiness.isClear)
        #expect(readiness.nextStep == .phasesLeft(2))
    }

    @Test func aPlanWithoutPhasesWorksAsBefore() {
        let plan = BuildPlan(title: "Small", status: .building)
        plan.what = "W"
        plan.why = "Y"
        plan.doneWhen = "D"
        context.insert(plan)
        #expect(plan.phasesComplete)
        #expect(plan.phaseStep == nil)
        #expect(plan.nextAction?.kind == .change(.moveToHardening))
    }

    @Test func phasesGoWithTheirPlanWhenItsPurged() throws {
        let (plan, first, _) = planWithPhases()
        let task = DevTask(title: "Survivor")
        context.insert(task)
        first.addTask(task)
        try context.save()

        context.delete(plan)
        try context.save()
        #expect(try context.fetch(FetchDescriptor<PlanPhase>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<DevTask>()).map(\.title) == ["Survivor"])
    }
}
