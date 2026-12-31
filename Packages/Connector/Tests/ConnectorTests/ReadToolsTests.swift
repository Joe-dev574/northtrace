//
//  ReadToolsTests.swift
//  ConnectorTests
//
//  The read tools (Phase 9, file 102) against an in-memory store: never the real one.
//

import Core
import Foundation
import SwiftData
import Testing
@testable import Connector

@MainActor
struct ReadToolsTests {

    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private var toolbox: NorthTraceToolbox { NorthTraceToolbox(context: context, device: device) }
    private let device = DeviceIdentity(id: "test-mac", name: "Test")

    init() throws {
        container = try CoreSchema.makeInMemoryContainer()
    }

    private func call(_ name: String, _ arguments: [String: Any] = [:]) throws -> String {
        try toolbox.call(name, arguments: arguments)
    }

    @Test func everyListedToolAnswersAndNoneIsUnknown() throws {
        let names = toolbox.definitions.compactMap { $0["name"] as? String }
        #expect(names.contains("northtrace_status"))
        #expect(names.contains("get_constitution"))
        #expect(!names.contains("helix_status"))
        #expect(throws: ConnectorToolError.unknownTool("helix_status")) { try call("helix_status") }
        #expect(try call("northtrace_status").hasPrefix("Connected to NorthTrace."))
    }

    @Test func listsLeaveOutTheTrashButGetSaysSo() throws {
        let kept = BuildPlan(title: "Sync")
        let gone = BuildPlan(title: "Old idea")
        [kept, gone].forEach(context.insert)
        gone.moveToTrash()
        let list = try call("list_build_plans")
        #expect(list.contains("Sync"))
        #expect(!list.contains("Old idea"))
        #expect(try call("get_build_plan", ["id": gone.id.uuidString]).contains("In the Trash"))
    }

    @Test func searchMatchesEveryWordInNotesAndPlans() throws {
        let note = Note.makeNew(type: .note, context: context)
        note.title = "Sync research"
        note.edit(markdown: "Two Macs agree on the café list", by: device)
        let plan = BuildPlan(title: "Sync engine")
        context.insert(plan)
        let found = try call("search", ["query": "sync cafe"])
        #expect(found.contains("Sync research"))
        #expect(!found.contains("Sync engine"))
        #expect(try call("search", ["query": "nothing like this"]).hasPrefix("Nothing in NorthTrace matches"))
    }

    @Test func getNoteGivesItsStoredWords() throws {
        let note = Note.makeNew(type: .note, context: context)
        note.title = "Plan"
        note.edit(markdown: "# Heading\nBody text", by: device)
        let text = try call("get_note", ["id": note.id.uuidString])
        #expect(text.contains("# Plan (id: \(note.id))"))
        #expect(text.contains("Body text"))
    }

    @Test func badIdsAndMissingItemsSayWhy() throws {
        #expect(throws: ConnectorToolError.failed("id must be an id from NorthTrace.")) {
            try call("get_note", ["id": "not-an-id"])
        }
        let missing = UUID()
        #expect(throws: ConnectorToolError.failed("No issue with id \(missing).")) {
            try call("get_issue", ["id": missing.uuidString])
        }
    }

    @Test func decisionFiltersTakeTheNamesPeopleSee() throws {
        let kept = try #require(Decision.makeNew(titled: "Use SwiftData", context: context))
        let dropped = try #require(Decision.makeNew(titled: "Use Core Data", context: context))
        dropped.withdraw()
        let inEffect = try call("list_decisions", ["status": "In effect"])
        #expect(inEffect.contains("Use SwiftData"))
        #expect(!inEffect.contains("Use Core Data"))
        #expect(try call("list_decisions", ["status": "withdrawn"]).contains("Use Core Data"))
        #expect(throws: ConnectorToolError.self) { try call("list_decisions", ["status": "superseded-ish"]) }
        _ = kept
    }

    @Test func upcomingTasksAreTheNextSevenDays() throws {
        let now = Date.now
        let soon = UserTask(title: "Soon", dueDate: now.addingTimeInterval(2 * 86_400))
        let later = UserTask(title: "Later", dueDate: now.addingTimeInterval(20 * 86_400))
        [soon, later].forEach(context.insert)
        let upcoming = try call("list_tasks", ["due": "upcoming"])
        #expect(upcoming.contains("Soon"))
        #expect(!upcoming.contains("Later"))
    }

    @Test func aPlanShowsItsPhasesAndNextStep() throws {
        let plan = BuildPlan(title: "Sync", status: .building)
        context.insert(plan)
        plan.setText("W", of: .what)
        plan.setText("Y", of: .why)
        plan.setText("- D", of: .doneWhen)
        let phase = try #require(plan.makePhase(titled: "Model", context: context))
        phase.setGoal("The data model")
        let text = try call("get_build_plan", ["id": plan.id.uuidString])
        #expect(text.contains("### Phase 1: Model"))
        #expect(text.contains("Goal: The data model"))
        #expect(text.contains("Next step: write the spec for phase 1"))
    }

    @Test func theConstitutionForAPlanIsTheSharedOneThenItsOwn() throws {
        let fallback = try Constitution.ensureDefault(in: context)
        fallback.techStack = "Swift 6"
        let plan = BuildPlan(title: "Sync")
        context.insert(plan)
        let text = try call("get_constitution", ["plan_id": plan.id.uuidString])
        #expect(text.contains("# Constitution: \(fallback.name)"))
        #expect(text.contains("Swift 6"))
        #expect(try call("get_constitution").contains("Default"))
    }

    @Test func todayFindsTheDailyNoteByItsDay() throws {
        let note = Note.openDaily(for: .now, summary: { DailySummary() }, by: device, context: context).note
        note.edit(markdown: "Standup notes", by: device)
        let text = try call("get_today")
        #expect(text.contains("## Daily note (id: \(note.id))"))
        #expect(text.contains("Standup notes"))
    }
}
