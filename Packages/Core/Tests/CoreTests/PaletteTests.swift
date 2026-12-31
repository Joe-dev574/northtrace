import Foundation
import SwiftData
import Testing
@testable import Core

struct PaletteMatcherTests {

    @Test func tiersRankPrefixThenWordThenContainedThenInOrder() throws {
        let prefix = try #require(PaletteMatcher.score("Today", query: "to"))
        let word = try #require(PaletteMatcher.score("Go to Notes", query: "to"))
        let contained = try #require(PaletteMatcher.score("Photos", query: "to"))
        let inOrder = try #require(PaletteMatcher.score("Today", query: "tdy"))
        #expect(prefix > word && word > contained && contained > inOrder)
        #expect(PaletteMatcher.score("Notes", query: "xyz") == nil)
    }

    /// Shorter titles win ties, so "to" puts Today above a longer title starting the same way.
    @Test func shorterTitlesWinTies() throws {
        let short = try #require(PaletteMatcher.score("Today", query: "to"))
        let long = try #require(PaletteMatcher.score("Tomorrow's long planning list", query: "to"))
        #expect(short > long)
    }

    @Test func caseAndAccentsAreIgnoredAndBlankMatchesAll() {
        #expect(PaletteMatcher.score("Café menu", query: "CAFE") != nil)
        #expect(PaletteMatcher.score("Anything", query: "  ") == 0)
        #expect(PaletteMatcher.score("", query: "a") == nil)
    }
}

@MainActor
struct PaletteTests {

    @Test func rowsCoverActionsPlacesAndLiveItems() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let note = Note(title: "Kitchen plan"), trashed = Note(title: "Kitchen old")
        let project = Project(title: "House"), archived = Project(title: "Garage")
        [note, trashed].forEach { context.insert($0) }
        [project, archived].forEach { context.insert($0) }
        trashed.moveToTrash()
        archived.isArchived = true

        let items = Palette.items(notes: [note, trashed], tasks: [], projects: [project, archived], plans: [],
                                  decisions: [], issues: [], releases: [])
        #expect(items.filter { $0.group == .actions }.count == Palette.Action.allCases.count)
        #expect(items.filter { $0.group == .places }.count == Palette.places.count)
        #expect(items.contains { $0.destination == .item(.note(note.id)) })
        #expect(!items.contains { $0.destination == .item(.note(trashed.id)) })
        #expect(items.filter { $0.group == .projects }.map(\.title) == ["House"])
    }

    @Test func resultsGroupInOrderBestFirstAndCutToTheLimit() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let notes = (0..<10).map { Note(title: "Kitchen \($0)") }
        notes.forEach { context.insert($0) }
        let exact = Note(title: "Kitchen")
        context.insert(exact)

        let items = Palette.items(notes: notes + [exact], tasks: [], projects: [], plans: [],
                                  decisions: [], issues: [], releases: [])
        let results = Palette.results(items, query: "kitchen")
        #expect(results.map(\.group) == [.notes])
        #expect(results.first?.items.count == Palette.Group.notes.limit)
        #expect(results.first?.items.first?.title == "Kitchen")    // shortest title first

        // Blank: every group with rows, in display order.
        let all = Palette.results(items, query: "")
        #expect(all.map(\.group) == [.actions, .places, .notes])
        // A place by name.
        #expect(Palette.results(items, query: "trash").first?.items.first?.destination == .place(.trash))
    }
}
