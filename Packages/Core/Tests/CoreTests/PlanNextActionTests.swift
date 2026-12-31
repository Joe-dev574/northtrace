import Foundation
import SwiftData
import Testing
@testable import Core

struct PlanNextActionTests {

    private func readiness(tasks: [String] = [], issues: [IssueSeverity] = [], questions: String = "") -> ShipReadiness {
        ShipReadiness(
            openTasks: tasks,
            openIssues: issues.map { .init(title: "Issue", severity: $0) },
            openQuestionsText: questions,
            doneCriteriaText: "Works"
        )
    }

    private func next(
        _ status: BuildStatus,
        missing: [PlanSection] = [],
        _ readiness: ShipReadiness? = nil,
        hardening: (done: Int, total: Int)? = nil
    ) -> PlanNextAction? {
        PlanNextAction.make(status: status, missing: missing, readiness: readiness ?? self.readiness(), hardening: hardening)
    }

    @Test func ideaStartsShapingEvenWithBlankSections() {
        #expect(next(.idea, missing: [.what, .why]) == .init(label: .startShaping, kind: .change(.startShaping)))
    }

    @Test func shapingAsksForTheFirstBlankSectionThenStartBuilding() {
        #expect(next(.shaping, missing: [.why, .doneWhen]) == .init(label: .fillIn(.why), kind: .go(.section(.why))))
        #expect(next(.shaping) == .init(label: .startBuilding, kind: .change(.startBuilding)))
    }

    @Test func buildingClearsUrgentIssuesThenTasksThenMovesToHardening() {
        #expect(next(.building, readiness(tasks: ["A"], issues: [.critical])) == .init(label: .criticalIssues(1), kind: .go(.issues)))
        #expect(next(.building, readiness(issues: [.high, .high]))?.label == .highIssues(2))
        #expect(next(.building, readiness(tasks: ["A", "B", "C"])) == .init(label: .tasksLeft(3), kind: .go(.tasks)))
        // Low issues and open questions are cleared in Hardening.
        #expect(next(.building, readiness(issues: [.low], questions: "- Which API?")) == .init(label: .moveToHardening, kind: .change(.moveToHardening)))
        #expect(next(.building)?.kind == .change(.moveToHardening))
    }

    @Test func hardeningClearsIssuesQuestionsAndChecklistThenShips() {
        #expect(next(.hardening, readiness(issues: [.critical]))?.kind == .go(.issues))
        #expect(next(.hardening, readiness(questions: "- A?\n- [x] B?")) == .init(label: .openQuestions(1), kind: .go(.section(.openQuestions))))
        #expect(next(.hardening, readiness(tasks: ["VoiceOver pass"]), hardening: (6, 7)) == .init(label: .finishHardening(done: 6, total: 7), kind: .go(.tasks)))
        #expect(next(.hardening, readiness(tasks: ["Extra"]), hardening: (7, 7))?.label == .tasksLeft(1))
        #expect(next(.hardening, readiness(issues: [.medium]))?.label == .openIssues(1))
        #expect(next(.hardening) == .init(label: .shipIt, kind: .shipIt))
    }

    @Test func pausedFillsBlanksBeforeResumingAndShippedHasNoNudge() {
        #expect(next(.paused, missing: [.doneWhen])?.label == .fillIn(.doneWhen))
        #expect(next(.paused) == .init(label: .resumeBuilding, kind: .change(.resumeBuilding)))
        #expect(next(.shipped) == nil)
    }

    @Test func stageChangesAreMarked() {
        #expect(PlanNextAction(label: .startBuilding, kind: .change(.startBuilding)).isStageChange)
        #expect(!PlanNextAction(label: .shipIt, kind: .shipIt).isStageChange)
        #expect(!PlanNextAction(label: .tasksLeft(1), kind: .go(.tasks)).isStageChange)
    }

    @Test func doingTheNextStepIsOneNamedUndoStep() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let manager = UndoManager()
        context.undoManager = manager
        let plan = BuildPlan(title: "Sync", status: .shaping)
        plan.what = "W"
        plan.why = "Y"
        plan.doneWhen = "D"
        context.insert(plan)
        try context.save()
        manager.removeAllActions()

        let next = try #require(plan.nextAction)
        #expect(plan.performStageChange(next, undoManager: manager))
        #expect(plan.status == .building)
        #expect(manager.undoActionName == "Start Building")
        try context.save()   // autosave runs before the person presses ⌘Z
        manager.undo()
        #expect(plan.status == .shaping)

        #expect(!plan.performStageChange(.init(label: .shipIt, kind: .shipIt), undoManager: manager))
        #expect(!plan.performStageChange(.init(label: .tasksLeft(1), kind: .go(.tasks)), undoManager: manager))
        #expect(plan.status == .shaping)
    }

    @Test func aRefusedGateChangesNothing() {
        let plan = BuildPlan(title: "Empty", status: .shaping)
        #expect(!plan.performStageChange(.init(label: .startBuilding, kind: .change(.startBuilding)), undoManager: nil))
        #expect(plan.status == .shaping)
    }

    @Test func aRealPlanCountsOnlyItsChecklistTasks() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let plan = BuildPlan(title: "Sync", status: .shaping)
        plan.what = "W"
        plan.why = "Y"
        plan.doneWhen = "D"
        context.insert(plan)
        #expect(plan.missingRequiredSections.isEmpty)
        #expect(plan.hardeningProgress == nil)
        #expect(plan.nextAction?.kind == .change(.startBuilding))

        plan.startBuilding()
        plan.harden()
        let extra = DevTask(title: "Extra")
        context.insert(extra)
        plan.addTask(extra)
        (plan.tasks ?? []).first { $0.hardeningCheck == .allTestsPass }?.complete()

        let total = HardeningCheck.allCases.count
        #expect(plan.nextAction?.label == .finishHardening(done: 1, total: total))
    }
}

struct HardeningCheckTests {

    @Test func storedValuesNeverChange() {
        #expect(HardeningCheck.allCases.map(\.rawValue) == [
            "allTestsPass", "voiceOver", "dynamicType", "contrast", "themes", "performance", "noUrgentIssues",
        ])
    }
}
