import Foundation
import SwiftData
import Testing
@testable import Core

@MainActor
struct SpotlightPlanTests {

    private func entry(_ id: String, at time: TimeInterval) -> SpotlightEntry {
        SpotlightEntry(identifier: id, kind: .note, title: id, details: "", projectName: nil, dueDate: nil,
                       keywords: [], updatedAt: Date(timeIntervalSinceReferenceDate: time))
    }

    /// Only new or changed items are sent; items no longer there (deleted, even while the app
    /// was closed) are removed.
    @Test func onlyChangesAreSentAndGoneItemsRemoved() {
        let indexed = ["a": Date(timeIntervalSinceReferenceDate: 1), "b": Date(timeIntervalSinceReferenceDate: 1),
                       "gone": Date(timeIntervalSinceReferenceDate: 1)]
        let (send, remove) = SpotlightPlan.changes(entries: [entry("a", at: 1), entry("b", at: 2), entry("c", at: 1)],
                                                   indexed: indexed)
        #expect(send.map(\.identifier) == ["b", "c"])
        #expect(remove == ["gone"])
    }

    @Test func duplicateRowsAreSentOnceTheNewest() {
        let (send, _) = SpotlightPlan.changes(entries: [entry("a", at: 1), entry("a", at: 5)], indexed: [:])
        #expect(send.count == 1 && send.first?.updatedAt == Date(timeIntervalSinceReferenceDate: 5))
    }

    /// The Trash isn't searchable; a note's words go to Spotlight only when allowed.
    @Test func theTrashIsLeftOutAndNoteTextIsOptIn() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let kept = Note(title: "Trip", type: .note), trashed = Note(title: "Old", type: .note)
        let task = UserTask(title: "Pack"), project = Project(title: "Holiday")
        [kept, trashed].forEach(context.insert)
        context.insert(task)
        context.insert(project)
        kept.edit(markdown: "Passport and tickets", by: DeviceIdentity(id: "test-mac", name: "Test"))
        trashed.moveToTrash()

        let without = SpotlightPlan.entries(notes: [kept, trashed], tasks: [task], projects: [project], includesNoteText: false)
        #expect(without.map(\.title).sorted() == ["Holiday", "Pack", "Trip"])
        #expect(without.first { $0.kind == .note }?.details == "")
        #expect(without.first { $0.kind == .note }?.identifier == NavigationTarget.note(kept.id).url?.absoluteString)

        let with = SpotlightPlan.entries(notes: [kept], tasks: [], projects: [], includesNoteText: true)
        #expect(with.first?.details.contains("Passport") == true)
    }
}
