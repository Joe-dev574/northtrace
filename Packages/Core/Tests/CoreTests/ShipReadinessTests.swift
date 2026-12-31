import Foundation
import Testing
@testable import Core

struct ShipReadinessTests {

    private func readiness(
        tasks: [String] = [],
        issues: [ShipReadiness.OpenIssue] = [],
        questions: String = "",
        done: String = "",
        missing: [PlanSection] = []
    ) -> ShipReadiness {
        ShipReadiness(
            openTasks: tasks,
            openIssues: issues,
            openQuestionsText: questions,
            doneCriteriaText: done,
            missingSections: missing
        )
    }

    @Test func lineParsingStripsBulletsNumbersAndCheckboxes() {
        let text = "- one\n* two\n• three\n1. four\n2) five\n- [ ] six\n\n   \n"
        #expect(ShipReadiness.lines(in: text, droppingAnswered: false) == ["one", "two", "three", "four", "five", "six"])
    }

    @Test func questionsMarkedXCountAsAnswered() {
        #expect(readiness(questions: "- [x] Migration?\n- [X] Backcompat?\n- Edge cases?").openQuestions == ["Edge cases?"])
    }

    @Test func doneWhenKeepsTickedLinesWithoutTheMarker() {
        #expect(readiness(done: "- [x] Tests pass\n- Docs updated").doneCriteria == ["Tests pass", "Docs updated"])
    }

    @Test func issuesSortMostSevereFirst() {
        let r = readiness(issues: [
            .init(title: "low", severity: .low),
            .init(title: "crit", severity: .critical),
            .init(title: "med", severity: .medium),
            .init(title: "high", severity: .high),
        ])
        #expect(r.openIssues.map(\.title) == ["crit", "high", "med", "low"])
        #expect(r.urgentIssues.map(\.title) == ["crit", "high"])
    }

    @Test func clearOnlyWhenNothingIsOpen() {
        #expect(readiness(done: "- Works").isClear)
        #expect(!readiness(tasks: ["x"]).isClear)
        #expect(!readiness(questions: "- Why?").isClear)
        #expect(!readiness(missing: [.why]).isClear)
        #expect(readiness(questions: "- [x] Why?").isClear)
    }

    @Test func nextStepFollowsTheBlockingOrder() {
        #expect(readiness(tasks: ["t"], missing: [.why]).nextStep == .fillIn(.why))
        #expect(readiness(tasks: ["t"], issues: [.init(title: "c", severity: .critical)]).nextStep == .criticalIssues(1))
        #expect(readiness(issues: [.init(title: "h", severity: .high), .init(title: "h2", severity: .high)]).nextStep == .highIssues(2))
        #expect(readiness(tasks: ["t"], questions: "- a?\n- b?").nextStep == .openQuestions(2))
        #expect(readiness(tasks: ["t", "u", "v"]).nextStep == .tasksLeft(3))
        #expect(readiness(issues: [.init(title: "m", severity: .medium)]).nextStep == .openIssues(1))
        #expect(readiness().nextStep == .readyToShip)
    }

    @Test func aPlanReportsItsOwnGateAndSkipsTheTrash() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let plan = BuildPlan(title: "Widgets")
        context.insert(plan)
        plan.what = "Home screen widgets"
        plan.openQuestions = "- [x] Sizes?\n- Refresh rate?"
        // Why and Done when are blank; Context and Risks don't count (they're optional).

        let open = DevTask(title: "Timeline provider")
        let done = DevTask(title: "Scaffold")
        let trashedTask = DevTask(title: "Old idea")
        for task in [open, done, trashedTask] {
            context.insert(task)
            plan.addTask(task)
        }
        done.complete()
        trashedTask.moveToTrash()

        let high = IssueLog(title: "Crash", severity: .high)
        let trashedIssue = IssueLog(title: "Gone", severity: .critical)
        for issue in [high, trashedIssue] {
            context.insert(issue)
            issue.link(to: plan)
        }
        trashedIssue.moveToTrash()

        let readiness = ShipReadiness(plan: plan)
        #expect(readiness.missingSections == [.why, .doneWhen])
        #expect(readiness.openTasks == ["Timeline provider"])
        #expect(readiness.openIssues.map(\.title) == ["Crash"])
        #expect(readiness.openQuestions == ["Refresh rate?"])
        #expect(readiness.nextStep == .fillIn(.why))
    }

    /// The sheet's Ship button follows the model's gate: sections and phases block, the rest warns.
    @Test func onlySectionsAndPhasesBlockShipping() {
        #expect(readiness(tasks: ["Polish"], issues: [.init(title: "Crash", severity: .critical)], questions: "- Edge?").canShip)
        #expect(!readiness(missing: [.what]).canShip)
        let phases = ShipReadiness(openTasks: [], openIssues: [], openQuestionsText: "", doneCriteriaText: "",
                                   unfinishedPhases: ["Phase 2"])
        #expect(!phases.canShip && !phases.isClear)
    }
}
