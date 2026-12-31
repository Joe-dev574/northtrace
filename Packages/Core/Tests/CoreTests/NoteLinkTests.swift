import Foundation
import SwiftData
import Testing
@testable import Core

struct NoteLinkTests {

    private func note(_ title: String, created: TimeInterval = 0) -> Note {
        let note = Note(title: title)
        note.createdAt = Date(timeIntervalSince1970: created)
        return note
    }

    // MARK: - Suggestions

    @Test func titlesStartingWithTheQueryComeFirst() {
        let notes = [note("Roadmap"), note("Launch plan"), note("Plan B"), note("Planning"), note("Other")]
        #expect(SyncResolver.suggestions(for: "plan", in: notes).map(\.title) == ["Plan B", "Planning", "Launch plan"])
    }

    /// Helix deduplicated titles, so the second note with a title couldn't be linked.
    @Test func notesWithTheSameTitleAreBothOffered() {
        let first = note("Plan", created: 1), second = note("Plan", created: 2)
        let offered = SyncResolver.suggestions(for: "Plan", in: [first, second])
        #expect(Set(offered.map(\.id)) == [first.id, second.id])
    }

    @Test func theTrashTheNoteBeingEditedAndBlankTitlesAreLeftOut() {
        let editing = note("Plan here"), trashed = note("Plan old"), blank = note("   "), kept = note("Plan kept")
        trashed.moveToTrash()
        let offered = SyncResolver.suggestions(for: "plan", in: [editing, trashed, blank, kept], excluding: editing.id)
        #expect(offered.map(\.title) == ["Plan kept"])
    }

    @Test func anEmptyQueryOffersTheFirstTitlesAlphabetically() {
        let notes = (1...12).map { note(String(format: "Note %02d", $0)) }.shuffled()
        let offered = SyncResolver.suggestions(for: "", in: notes)
        #expect(offered.count == 8)
        #expect(offered.first?.title == "Note 01")
    }

    @Test func accentsAndCaseDontMatter() {
        #expect(SyncResolver.suggestions(for: "cafe", in: [note("Café notes")]).count == 1)
    }

    // MARK: - Backlinks

    @Test func backlinksAreNotesWhoseBodyHoldsTheLink() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let device = DeviceIdentity(id: "mac", name: "Mac")
        let target = note("Launch"), linking = note("Weekly"), other = note("Other"), trashed = note("Old")
        for item in [target, linking, other, trashed] { context.insert(item) }
        let link = try #require(SyncResolver.link(toNote: target.id)).absoluteString
        linking.edit(markdown: "See [Launch](\(link))", by: device)
        trashed.edit(markdown: "Was [Launch](\(link))", by: device)
        trashed.moveToTrash()
        other.edit(markdown: "No links", by: device)
        target.edit(markdown: "Itself: \(link)", by: device)
        try context.save()

        #expect(target.backlinks(in: context).map(\.title) == ["Weekly"])
        // Renaming the target doesn't break the link: it's by id.
        target.title = "Launch, renamed"
        #expect(target.backlinks(in: context).map(\.title) == ["Weekly"])
    }
}
