import Foundation
import SwiftData
import Testing
@testable import Core

struct NoteTaskExtractorTests {

    private func lines(_ text: String) -> [NoteTaskExtractor.Line] {
        text.components(separatedBy: "\n").map { NoteTaskExtractor.Line($0) }
    }

    @Test func aMarkerBeforeOrAfterTheWordsProposesADatedTask() throws {
        let found = NoteTaskExtractor.proposals(in: lines("""
            >tomorrow 9am prep for standup
            email Sam >Friday
            """))
        #expect(found.map(\.title) == ["prep for standup", "email Sam"])
        #expect(found.allSatisfy { $0.dueDate != nil })
        #expect(found.map(\.line) == [0, 1])
    }

    /// A Markdown quote, a `>` with no date, code and fenced examples aren't tasks.
    @Test func quotesCodeAndStrayMarkersAreNotTasks() {
        let found = NoteTaskExtractor.proposals(in: lines("""
            > quoted text tomorrow
            a>b is true
            Write `>tomorrow call Sam` to make a task
            ```
            >tomorrow inside a fence
            ```
            Plain line
            """))
        #expect(found.isEmpty)
    }

    @Test func uncheckedItemsAreTasksWithOrWithoutADate() {
        let found = NoteTaskExtractor.proposals(in: [
            .init("buy milk", checklist: false),
            .init("call mom >in 3 days", checklist: false),
            .init("already done", checklist: true),
        ])
        #expect(found.map(\.title) == ["buy milk", "call mom"])
        #expect(found.first?.dueDate == nil)
        #expect(found.last?.dueDate != nil)
        #expect(found.allSatisfy { $0.isChecklistItem })
    }

    @Test func repeatsAndTasksAlreadyMadeAreLeftOut() {
        let found = NoteTaskExtractor.proposals(in: [
            .init("Buy  Milk", checklist: false),
            .init("buy milk", checklist: false),
            .init("Call Sam", checklist: false),
        ], excluding: ["call sam"])
        #expect(found.map(\.title) == ["Buy  Milk"])
        #expect(found.first?.id == "buy milk")
    }

    @Test func listMarkersAndTrailingPunctuationAreTrimmed() {
        let found = NoteTaskExtractor.proposals(in: lines("- send the invoice. >tomorrow\n1. Ready? >Friday"))
        #expect(found.map(\.title) == ["send the invoice", "Ready?"])
    }
}

@MainActor
struct NoteMakeTasksTests {

    @Test func reviewedTasksAreLinkedDatedAndSentAsChosen() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "Kitchen")
        let note = Note(title: "Plans")
        context.insert(project)
        context.insert(note)
        note.assign(to: project)
        let due = Date(timeIntervalSinceReferenceDate: 800_000_000)

        let made = note.makeTasks([
            .init(title: "Order tiles", dueDate: due, sendsToReminders: true),
            .init(title: "  ", dueDate: nil, sendsToReminders: false),
            .init(title: "Call the plumber", dueDate: nil, sendsToReminders: false),
        ])
        #expect(made.map(\.title) == ["Order tiles", "Call the plumber"])
        #expect(made[0].dueDate == due && made[0].sendsToReminders)
        #expect(!made[1].sendsToReminders)
        #expect(made.allSatisfy { $0.project === project && ($0.linkedNotes ?? []).contains { $0 === note } })

        // Made, they're no longer proposed.
        let found = note.taskProposals(in: [.init("order tiles", checklist: false), .init("Paint >Friday")])
        #expect(found.map(\.title) == ["Paint"])
    }
}
