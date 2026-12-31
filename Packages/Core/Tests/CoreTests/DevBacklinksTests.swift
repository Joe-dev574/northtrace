import Foundation
import SwiftData
import Testing
@testable import Core

/// Plans, issues and decisions that link to a note by id show as its backlinks.
struct DevBacklinksTests {

    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try CoreSchema.makeInMemoryContainer()
    }

    private func markdownLink(to note: Note) throws -> String {
        let url = try #require(SyncResolver.link(toNote: note.id))
        return "See [\(note.title)](\(url.absoluteString))."
    }

    @Test func linksInSectionsNotesAndRationaleCount() throws {
        let note = Note(title: "Research")
        context.insert(note)
        let link = try markdownLink(to: note)

        let plan = BuildPlan(title: "Sync")
        context.insert(plan)
        plan.setText(link, of: .context)
        let issue = try #require(IssueLog.makeNew(titled: "Crash", context: context))
        issue.setResolution(link)
        let decision = try #require(Decision.makeNew(titled: "Use SwiftData", context: context))
        decision.setAlternatives(link)
        let unrelated = try #require(Decision.makeNew(titled: "Other", context: context))

        let items = DevBacklinks.items(linkingTo: note.id, plans: [plan], issues: [issue], decisions: [decision, unrelated])
        #expect(Set(items.map(\.target)) == [.plan(plan.id), .issue(issue.id), .decision(decision.id)])
    }

    @Test func aPhaseSpecAndLearningsCount() throws {
        let note = Note(title: "Research")
        context.insert(note)
        let plan = BuildPlan(title: "Sync")
        context.insert(plan)
        let phase = try #require(plan.makePhase(titled: "Model", context: context))
        phase.setDoneWhen(try markdownLink(to: note))
        #expect(DevBacklinks.items(linkingTo: note.id, plans: [plan], issues: [], decisions: []).count == 1)

        let other = BuildPlan(title: "Themes")
        context.insert(other)
        other.setLearnings(try markdownLink(to: note))
        #expect(DevBacklinks.items(linkingTo: note.id, plans: [other], issues: [], decisions: []).count == 1)
    }

    @Test func theTrashAndOtherNotesAreLeftOut() throws {
        let note = Note(title: "Research")
        let otherNote = Note(title: "Elsewhere")
        [note, otherNote].forEach(context.insert)
        let issue = try #require(IssueLog.makeNew(titled: "Crash", context: context))
        issue.setNotes(try markdownLink(to: otherNote))
        let trashed = try #require(IssueLog.makeNew(titled: "Old", context: context))
        trashed.setNotes(try markdownLink(to: note))
        trashed.moveToTrash()
        #expect(DevBacklinks.items(linkingTo: note.id, plans: [], issues: [issue, trashed], decisions: []).isEmpty)
    }
}
