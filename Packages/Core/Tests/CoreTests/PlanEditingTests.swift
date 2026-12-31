import Foundation
import SwiftData
import Testing
@testable import Core

/// Editing a plan, its tasks and phases from the plan screen, and exporting it (file 91).
struct PlanEditingTests {

    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try CoreSchema.makeInMemoryContainer()
    }

    private func makePlan(_ title: String = "Sync", status: BuildStatus = .building) -> BuildPlan {
        let plan = BuildPlan(title: title, status: status)
        context.insert(plan)
        return plan
    }

    private let earlier = Date(timeIntervalSince1970: 1_000)
    private let later = Date(timeIntervalSince1970: 2_000)

    // MARK: - Fields

    @Test func editsStampThePlanOnlyWhenSomethingChanges() {
        let plan = makePlan()
        plan.setText("Offline first", of: .what, at: earlier)
        #expect(plan.what == "Offline first")
        #expect(plan.updatedAt == earlier)
        plan.setText("Offline first", of: .what, at: later)
        #expect(plan.updatedAt == earlier)
        plan.rename(to: "Sync v2", at: later)
        #expect(plan.title == "Sync v2")
        #expect(plan.updatedAt == later)
    }

    @Test func referencesAreTrimmedAndBlankClearsThem() {
        let plan = makePlan()
        plan.setReference(.pullRequest, to: "  https://github.com/t/n/pull/4 ")
        #expect(plan.prURL == "https://github.com/t/n/pull/4")
        #expect(plan.referenceURL(.pullRequest)?.host() == "github.com")
        plan.setReference(.commit, to: "a1b2c3")
        #expect(plan.referenceURL(.commit) == nil)
        plan.setReference(.pullRequest, to: "   ")
        #expect(plan.prURL == nil)
    }

    @Test func onlyWebAddressesOpen() {
        let plan = makePlan()
        plan.setReference(.ticket, to: "file:///etc/hosts")
        #expect(plan.referenceURL(.ticket) == nil)
    }

    // MARK: - Tasks

    @Test func newTasksGoAtTheEndAndOpenOnesListFirst() throws {
        let plan = makePlan()
        let first = try #require(plan.makeTask(titled: " Model ", context: context))
        let second = try #require(plan.makeTask(titled: "Screens", context: context))
        #expect(plan.makeTask(titled: "  ", context: context) == nil)
        #expect(first.title == "Model")
        #expect(second.sortIndex > first.sortIndex)
        first.toggleCompletion()
        #expect(plan.sortedTasks.map(\.title) == ["Screens", "Model"])
    }

    @Test func aTaskMadeInAPhaseBelongsToIt() throws {
        let plan = makePlan()
        let phase = try #require(plan.makePhase(titled: "Model", context: context))
        let task = try #require(plan.makeTask(titled: "Schema", in: phase, context: context))
        #expect(task.phase === phase)
        #expect(task.buildPlan === plan)
    }

    @Test func promotingMakesOneFullTaskInThePlansProject() throws {
        let project = try #require(Project.makeNew(titled: "NorthTrace", context: context))
        let plan = makePlan()
        plan.assign(to: project)
        let devTask = try #require(plan.makeTask(titled: "Ship it", context: context))
        let task = try #require(devTask.promoteToNewTask(context: context))
        #expect(task.title == "Ship it")
        #expect(task.project === project)
        #expect(!task.sendsToReminders)
        #expect(devTask.promoteToNewTask(context: context) === task)
    }

    @Test func tickingAndRenamingReachThePromotedTask() throws {
        let plan = makePlan()
        let devTask = try #require(plan.makeTask(titled: "Ship it", context: context))
        let task = try #require(devTask.promoteToNewTask(context: context))
        devTask.toggleCompletion()
        #expect(task.isCompleted)
        devTask.rename(to: "Ship it today")
        #expect(task.title == "Ship it today")
        devTask.toggleCompletion()
        #expect(!task.isCompleted)
    }

    // MARK: - Phases

    @Test func onlyUpcomingPhasesMove() throws {
        let plan = makePlan()
        let first = try #require(plan.makePhase(titled: "Model", context: context))
        let second = try #require(plan.makePhase(titled: "Screens", context: context))
        let third = try #require(plan.makePhase(titled: "Sync", context: context))
        #expect(plan.makePhase(titled: " ", context: context) == nil)

        plan.movePhase(third, by: -1)
        #expect(plan.sortedPhases.map(\.title) == ["Model", "Sync", "Screens"])

        first.setGoal("The data model")
        first.setDoneWhen("- Tests pass")
        #expect(plan.startPhase(first))
        #expect(!plan.canMovePhase(third, by: -1))
        #expect(!plan.canMovePhase(first, by: 1))
        #expect(!plan.canMovePhase(second, by: 1))
    }

    @Test func removingAPhaseKeepsItsTasksInThePlan() throws {
        let plan = makePlan()
        let phase = try #require(plan.makePhase(titled: "Model", context: context))
        let task = try #require(plan.makeTask(titled: "Schema", in: phase, context: context))
        plan.removePhase(phase)
        #expect(phase.isInTrash)
        #expect(task.phase == nil)
        #expect(plan.sortedPhases.isEmpty)
        #expect(plan.sortedTasks.map(\.title) == ["Schema"])
    }

    // MARK: - Links

    @Test func aPlanCantGoUnderItselfOrItsPhasePlans() {
        let epic = makePlan("Epic")
        let child = makePlan("Child")
        let grandchild = makePlan("Grandchild")
        let other = makePlan("Other")
        child.setParent(epic)
        grandchild.setParent(child)
        let candidates = epic.parentCandidates(from: [epic, child, grandchild, other])
        #expect(candidates.map(\.title) == ["Other"])
    }

    @Test func linkListsSkipTheTrash() throws {
        let plan = makePlan()
        let kept = try #require(IssueLog.makeNew(titled: "Crash", severity: .critical, context: context))
        let trashed = try #require(IssueLog.makeNew(titled: "Typo", severity: .low, context: context))
        kept.link(to: plan)
        trashed.link(to: plan)
        trashed.moveToTrash()
        #expect(plan.liveIssues.map(\.title) == ["Crash"])
    }

    // MARK: - Export

    @Test func exportLeavesOutEmptyPartsAndTheTrash() throws {
        let plan = makePlan("Sync v2")
        plan.setText("Offline first", of: .what)
        plan.setText("- Two Macs agree", of: .doneWhen)
        let done = try #require(plan.makeTask(titled: "Model", context: context))
        done.toggleCompletion()
        let gone = try #require(plan.makeTask(titled: "Old idea", context: context))
        gone.moveToTrash()

        let files = PlanExport.files(of: plan)
        #expect(files.map(\.name) == ["plan.md", "tasks.md"])
        let planText = try #require(files.first?.text)
        #expect(planText.hasPrefix("# Sync v2\n"))
        #expect(planText.contains("## What\n\nOffline first"))
        #expect(!planText.contains("## Why"))
        #expect(files.last?.text == "# Tasks\n\n- [x] Model\n")
        #expect(PlanExport.markdown(of: plan).contains("\n\n---\n\n# Tasks"))
    }

    @Test func exportIncludesPhasesInOrder() throws {
        let plan = makePlan()
        let first = try #require(plan.makePhase(titled: "Model", context: context))
        first.setGoal("The data model")
        _ = plan.makePhase(titled: "Screens", context: context)
        let text = try #require(PlanExport.files(of: plan).first?.text)
        #expect(text.contains("### Phase 1: Model (upcoming)\n\n**Goal:** The data model"))
        #expect(text.contains("### Phase 2: Screens (upcoming)"))
    }

    @Test func folderNamesAreWordsJoinedByDashes() {
        #expect(PlanExport.folderName(for: makePlan("  v1.2: Dev Module! ")) == "v1-2-dev-module")
        #expect(PlanExport.folderName(for: makePlan("Café Sync")) == "café-sync")
        let untitled = makePlan("!!!")
        #expect(PlanExport.folderName(for: untitled).hasPrefix("plan-"))
    }
}
