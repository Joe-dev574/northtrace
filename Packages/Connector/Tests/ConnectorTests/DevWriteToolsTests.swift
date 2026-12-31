//
//  DevWriteToolsTests.swift
//  ConnectorTests
//
//  The Dev write tools (Phase 9, file 103) against an in-memory store: never the real one.
//  Ported from Helix 1's HelixConnectorDevToolsTests, plus phases, stage refusals, decisions
//  being replaced and the Trash, which NorthTrace adds.
//

import Core
import Foundation
import SwiftData
import Testing
@testable import Connector

@MainActor
struct DevWriteToolsTests {

    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private var toolbox: NorthTraceToolbox {
        NorthTraceToolbox(context: context, device: DeviceIdentity(id: "test-mac", name: "Test"))
    }

    init() throws {
        container = try CoreSchema.makeInMemoryContainer()
    }

    @discardableResult
    private func call(_ name: String, _ arguments: [String: Any] = [:]) throws -> String {
        try toolbox.call(name, arguments: arguments)
    }

    private func all<T: PersistentModel>(_ type: T.Type) -> [T] {
        (try? context.fetch(FetchDescriptor<T>())) ?? []
    }

    private func refused(_ name: String, _ arguments: [String: Any]) -> String? {
        do {
            try call(name, arguments)
            return nil
        } catch let error as ConnectorToolError {
            return error.message
        } catch {
            return "\(error)"
        }
    }

    private func readyPlan(_ title: String = "Sync") -> BuildPlan {
        let plan = BuildPlan(title: title)
        context.insert(plan)
        plan.setText("Two Macs", of: .what)
        plan.setText("Data loss", of: .why)
        plan.setText("- It works", of: .doneWhen)
        return plan
    }

    @Test func everyWriteToolIsListedAsAWrite() {
        let writes = toolbox.definitions.filter { (($0["annotations"] as? [String: Any])?["readOnlyHint"] as? Bool) == false }
        let names = Set(writes.compactMap { $0["name"] as? String })
        for name in ["create_build_plan", "set_plan_stage", "add_plan_phase", "set_phase_status", "add_plan_task",
                     "create_issue", "create_decision", "create_release", "record_review_submission",
                     "create_note", "append_to_note", "create_task", "move_to_trash"] {
            #expect(names.contains(name), "\(name)")
        }
        #expect(!names.contains("add_dev_task"))
    }

    @Test func newPlanStartsInShapingAndBuildingWaitsForWhatWhyAndDoneWhen() throws {
        let answer = try call("create_build_plan", ["title": "Sync", "what": "Two Macs"])
        let plan = try #require(all(BuildPlan.self).first)
        #expect(plan.status == .shaping)
        #expect(answer.contains("fill in"))
        #expect(refused("set_plan_stage", ["id": plan.id.uuidString, "stage": "building"])?.contains("Why") == true)
        try call("update_build_plan", ["id": plan.id.uuidString, "why": "Data loss", "done_when": "- Works"])
        try call("set_plan_stage", ["id": plan.id.uuidString, "stage": "building"])
        #expect(plan.status == .building)
    }

    @Test func aBuildingPlanCantHaveItsGateEmptied() throws {
        let plan = readyPlan()
        plan.startBuilding()
        #expect(refused("update_build_plan", ["id": plan.id.uuidString, "what": ""])?.contains("can't be emptied") == true)
        #expect(plan.what == "Two Macs")
        try call("update_build_plan", ["id": plan.id.uuidString, "risks": ""])
    }

    @Test func planNotesAddDatedLinesToLearnings() throws {
        let plan = readyPlan()
        try call("add_plan_note", ["plan_id": plan.id.uuidString, "text": "First"])
        try call("add_plan_note", ["plan_id": plan.id.uuidString, "text": "Second"])
        let lines = plan.learnings.split(separator: "\n")
        #expect(lines.count == 2)
        #expect(lines[1].hasSuffix(": Second"))
        #expect(lines[0].hasPrefix("- 20"))
    }

    @Test func constitutionsAreMadeEditedAndFollowedAndNamesStayUnique() throws {
        try call("create_constitution", ["name": "Swift", "tech_stack": "Swift 6", "shared": true])
        let swift = try #require(all(Constitution.self).first { $0.name == "Swift" })
        #expect(swift.techStack == "Swift 6")
        #expect(swift.isShared)
        #expect(refused("create_constitution", ["name": "swift"])?.contains("already exists") == true)
        try call("update_constitution", ["id": swift.id.uuidString, "constraints": "No Combine", "shared": false])
        #expect(swift.constraints == "No Combine")
        #expect(!swift.isShared)
        let plan = readyPlan()
        try call("update_build_plan", ["id": plan.id.uuidString, "constitution_id": swift.id.uuidString])
        #expect(plan.constitution === swift)
        #expect(swift.plans?.contains { $0 === plan } == true)
        try call("update_build_plan", ["id": plan.id.uuidString, "constitution_id": ""])
        #expect(plan.constitution == nil)
    }

    @Test func phasesGateTheirStartFinishAndTheMoveToHardening() throws {
        let plan = readyPlan()
        plan.startBuilding()
        try call("add_plan_phase", ["plan_id": plan.id.uuidString, "title": "Spike"])
        let phase = try #require(plan.sortedPhases.first)
        #expect(refused("set_phase_status", ["id": phase.id.uuidString, "action": "start"])?.contains("Goal") == true)
        try call("update_plan_phase", ["id": phase.id.uuidString, "goal": "Prove it", "done_when": "- Works"])
        try call("set_phase_status", ["id": phase.id.uuidString, "action": "start"])
        #expect(phase.status == .current)
        try call("add_plan_task", ["plan_id": plan.id.uuidString, "title": "Try it", "phase_id": phase.id.uuidString])
        #expect(refused("set_plan_stage", ["id": plan.id.uuidString, "stage": "hardening"])?.contains("Spike") == true)
        #expect(refused("set_phase_status", ["id": phase.id.uuidString, "action": "finish"])?.contains("open task") == true)
        let task = try #require(phase.tasks?.first)
        try call("set_plan_task_done", ["id": task.id.uuidString])
        try call("update_plan_phase", ["id": phase.id.uuidString, "done_when": "- [x] Works"])
        try call("set_phase_status", ["id": phase.id.uuidString, "action": "finish"])
        #expect(phase.status == .done)
        try call("set_plan_stage", ["id": plan.id.uuidString, "stage": "hardening"])
        #expect(plan.status == .hardening)
        #expect(plan.hardeningProgress != nil)
    }

    @Test func planTasksAreAddedTickedUntickedAndMoved() throws {
        let plan = readyPlan()
        try call("add_plan_task", ["plan_id": plan.id.uuidString, "title": "Write it", "details": "Soon", "tech_debt": true])
        let task = try #require(plan.tasks?.first)
        #expect(task.buildPlan === plan)
        #expect(task.details == "Soon")
        #expect(task.isTechDebt)
        try call("set_plan_task_done", ["id": task.id.uuidString])
        #expect(task.isCompleted)
        try call("set_plan_task_done", ["id": task.id.uuidString, "done": false])
        #expect(!task.isCompleted)
        let other = readyPlan("Other")
        let otherPhase = try #require(other.makePhase(titled: "One", context: context))
        #expect(refused("update_plan_task", ["id": task.id.uuidString, "phase_id": otherPhase.id.uuidString])?.contains("another plan") == true)
    }

    @Test func anIssueOnAPlanTakesThePlansProjectAndLinksBothWays() throws {
        let project = try #require(Project.makeNew(titled: "NorthTrace", context: context))
        let plan = readyPlan()
        plan.assign(to: project)
        try call("create_issue", ["title": "Crash", "severity": "High", "plan_id": plan.id.uuidString])
        let issue = try #require(all(IssueLog.self).first)
        #expect(issue.severity == .high)
        #expect(issue.plan === plan)
        #expect(plan.issues?.contains { $0 === issue } == true)
        #expect(issue.project === project)
        #expect(project.issues?.contains { $0 === issue } == true)
    }

    @Test func resolvingNeedsAResolutionAndADecisionLinksBothWays() throws {
        let issue = try #require(IssueLog.makeNew(titled: "Slow", context: context))
        #expect(refused("update_issue", ["id": issue.id.uuidString, "status": "resolved"])?.contains("resolution") == true)
        #expect(issue.status == .open)
        try call("create_decision", ["title": "Cache it", "rationale": "Speed", "resolves_issue_ids": [issue.id.uuidString]])
        let decision = try #require(all(Decision.self).first)
        #expect(issue.decision === decision)
        #expect(decision.resolvedIssues?.contains { $0 === issue } == true)
        try call("update_issue", ["id": issue.id.uuidString, "status": "Resolved", "resolution": "Cached"])
        #expect(issue.status == .resolved)
        #expect(issue.resolution == "Cached")
    }

    @Test func aDecisionCanBeReplacedWithdrawnAndReinstated() throws {
        try call("create_decision", ["title": "Old", "rationale": "Then"])
        let old = try #require(all(Decision.self).first)
        try call("create_decision", ["title": "New", "rationale": "Now", "replaces_id": old.id.uuidString])
        #expect(old.status == .replaced)
        try call("update_decision", ["id": old.id.uuidString, "status": "In effect"])
        #expect(old.status == .inEffect)
        try call("update_decision", ["id": old.id.uuidString, "status": "withdrawn"])
        #expect(old.status == .withdrawn)
        #expect(refused("update_decision", ["id": old.id.uuidString, "status": "replaced"]) != nil)
    }

    @Test func aReleaseGetsTheNextVersionAndItsChecklistAndWhatsNewIsLimited() throws {
        let project = try #require(Project.makeNew(titled: "NorthTrace", context: context))
        try call("create_release", ["project_id": project.id.uuidString])
        let first = try #require(project.releases?.first)
        #expect(first.kind == .firstRelease)
        #expect(!first.sortedChecklist.isEmpty)
        try call("create_release", ["project_id": project.id.uuidString])
        #expect(project.releases?.count == 2)
        #expect(refused("create_release", ["project_id": project.id.uuidString, "version": first.version])?.contains("already has") == true)
        let tooLong = String(repeating: "a", count: WhatsNewDraft.characterLimit + 1)
        #expect(refused("update_release", ["id": first.id.uuidString, "whats_new": tooLong]) != nil)
        let item = try #require(first.sortedChecklist.first)
        try call("update_release", ["id": first.id.uuidString, "check_item_ids": [item.id.uuidString], "stage": "Ready to Submit"])
        #expect(item.isDone)
        #expect(first.stage == .readyToSubmit)
        try call("update_release", ["id": first.id.uuidString, "uncheck_item_ids": [item.id.uuidString]])
        #expect(!item.isDone)
    }

    @Test func aRejectionRecordsTheSubmissionAndLogsAHighIssue() throws {
        let project = try #require(Project.makeNew(titled: "NorthTrace", context: context))
        let release = try #require(Release.makeNew(version: "1.0", kind: .firstRelease, project: project, context: context))
        let answer = try call("record_review_submission", ["release_id": release.id.uuidString, "outcome": "rejected",
                                                           "guidelines": "2.1", "apple_message": "Crashes on launch"])
        #expect(answer.contains("High issue"))
        let submission = try #require(release.latestSubmission)
        #expect(submission.outcome == .rejected)
        let issue = try #require(release.issues?.first)
        #expect(issue.severity == .high)
        #expect(issue.project === project)
        try call("set_review_outcome", ["submission_id": submission.id.uuidString, "outcome": "approved", "resolution": "Fixed"])
        #expect(submission.outcome == .approved)
        #expect(release.issues?.count == 1)
    }

    @Test func eachWriteIsOneUndoStepNamedForGrok() throws {
        let undo = UndoManager()
        context.undoManager = undo
        try call("create_issue", ["title": "Crash"])
        #expect(undo.undoActionName == "Grok: Log Issue")
        undo.undo()
        #expect(all(IssueLog.self).isEmpty)
    }

    @Test func badIdsAndUnknownValuesChangeNothing() throws {
        #expect(refused("create_issue", ["title": "Crash", "severity": "huge"])?.contains("severity must be one of") == true)
        #expect(refused("create_issue", ["title": "Crash", "plan_id": "nope"]) != nil)
        #expect(refused("create_issue", ["title": "Crash", "plan_id": UUID().uuidString])?.contains("No build plan") == true)
        #expect(all(IssueLog.self).isEmpty)
    }

    @Test func thingsInTheTrashCantBeChangedAndAPlanGoesWithItsTasks() throws {
        let plan = readyPlan()
        let task = try #require(plan.makeTask(titled: "Write it", context: context))
        try call("move_to_trash", ["kind": "plan", "id": plan.id.uuidString])
        #expect(plan.isInTrash)
        #expect(task.deletedAt == plan.deletedAt)
        #expect(refused("add_plan_note", ["plan_id": plan.id.uuidString, "text": "Hi"])?.contains("in the Trash") == true)
        #expect(try call("move_to_trash", ["kind": "plan", "id": plan.id.uuidString]).contains("already in the Trash"))
    }
}
