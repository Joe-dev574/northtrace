import Foundation
import SwiftData
import Testing
@testable import Core

@MainActor
struct SearchRankingTests {

    @Test func everyWordInAnyOrderAndAnyAccentMatches() {
        let task = UserTask(title: "Buy milk at the café")
        #expect(SearchRanking.tasks([task], query: "milk buy").count == 1)
        #expect(SearchRanking.tasks([task], query: "CAFE").count == 1)
        #expect(SearchRanking.tasks([task], query: "bread").isEmpty)
        #expect(SearchRanking.tasks([task], query: "   ").isEmpty)
    }

    @Test func titleMatchesComeFirstThenTheNewest() {
        let old = Date(timeIntervalSince1970: 1_000), new = Date(timeIntervalSince1970: 2_000)
        let inDetails = UserTask(title: "Call Sam")
        inDetails.details = "about the budget"
        inDetails.updatedAt = new
        let titledOld = UserTask(title: "Budget review")
        titledOld.updatedAt = old
        let titledNew = UserTask(title: "Budget draft")
        titledNew.updatedAt = new
        let trashed = UserTask(title: "Budget 2025")
        trashed.moveToTrash()

        let found = SearchRanking.tasks([inDetails, titledOld, trashed, titledNew], query: "budget")
        #expect(found.map(\.title) == ["Budget draft", "Budget review", "Call Sam"])
    }

    /// Notes are found by their words and tags, never by the stored rich text's codes.
    @Test func notesMatchTheirWordsAndTags() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let note = Note(title: "Trip", type: .note)
        context.insert(note)
        note.edit(markdown: "Pack the passport", by: DeviceIdentity(id: "test-mac", name: "Test"))
        let tag = Core.Tag(name: "travel")
        context.insert(tag)
        note.addTag(tag)

        #expect(SearchRanking.notes([note], query: "passport").count == 1)
        #expect(SearchRanking.notes([note], query: "travel").count == 1)
        #expect(SearchRanking.notes([note], query: "presentationIntent").isEmpty)
    }

    // MARK: - Everything else (the phone's search)

    @Test func devItemsMatchEveryWordInAnyField() {
        let plan = BuildPlan(title: "Sync rewrite")
        plan.why = "Duplicates appear after a merge"
        let issue = IssueLog(title: "Crash on launch", notes: "Only on the iPad")
        let decision = Decision(title: "Use CloudKit", rationale: "It's private and free")
        let constitution = Constitution(name: "Mac apps")
        constitution.techStack = "Swift 6, SwiftData"

        #expect(SearchRanking.plans([plan], query: "merge duplicates").count == 1)
        #expect(SearchRanking.issues([issue], query: "ipad crash").count == 1)
        #expect(SearchRanking.decisions([decision], query: "PRIVATE cloudkit").count == 1)
        #expect(SearchRanking.constitutions([constitution], query: "swiftdata").count == 1)
        #expect(SearchRanking.issues([issue], query: "crash android").isEmpty)
        #expect(SearchRanking.plans([plan], query: " ").isEmpty)
    }

    @Test func projectsAndReleasesSkipTheTrashAndRankTitlesFirst() {
        let old = Date(timeIntervalSince1970: 1_000), new = Date(timeIntervalSince1970: 2_000)
        let titled = Project(title: "Garden")
        titled.updatedAt = old
        let inSubtitle = Project(title: "Home", subtitle: "Garden shed")
        inSubtitle.updatedAt = new
        let trashed = Project(title: "Garden 2025")
        trashed.moveToTrash()
        #expect(SearchRanking.projects([inSubtitle, trashed, titled], query: "garden").map(\.title) == ["Garden", "Home"])

        let release = Release(version: "2.1")
        release.whatsNew = "Faster café search"
        #expect(SearchRanking.releases([release], query: "cafe faster").count == 1)
        #expect(SearchRanking.releases([release], query: "2.1").count == 1)
    }
}
