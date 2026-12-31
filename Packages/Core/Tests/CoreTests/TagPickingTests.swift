import Foundation
import SwiftData
import Testing
@testable import Core

@MainActor
struct TagPickingTests {

    @Test func aBlankNameMakesNoTag() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        #expect(Core.Tag.named("  \n", in: container.mainContext) == nil)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<Core.Tag>()) == 0)
    }

    @Test func aNewNameMakesATagWithItsColour() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let tag = try #require(Core.Tag.named(" Swift ", colorHex: "#10b981", in: container.mainContext))
        #expect(tag.name == "swift")
        #expect(tag.colorHex == "#10B981")
        #expect(try container.mainContext.fetchCount(FetchDescriptor<Core.Tag>()) == 1)
    }

    /// Helix's picker made the check itself; every picker now reuses the same tag.
    @Test func anExistingNameIsReusedWhateverItsCase() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let existing = Core.Tag(name: "swift", colorHex: "#3B82F6")
        container.mainContext.insert(existing)
        let found = Core.Tag.named("SWIFT", colorHex: "#EF4444", in: container.mainContext)
        #expect(found === existing)
        #expect(existing.colorHex == "#3B82F6")            // a live tag keeps its colour
        #expect(try container.mainContext.fetchCount(FetchDescriptor<Core.Tag>()) == 1)
    }

    @Test func aTrashedTagWithTheNameComesBack() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let trashed = Core.Tag(name: "trip")
        container.mainContext.insert(trashed)
        trashed.moveToTrash()
        let found = Core.Tag.named("Trip", colorHex: "#F59E0B", in: container.mainContext)
        #expect(found === trashed)
        #expect(!trashed.isInTrash)
        #expect(trashed.colorHex == "#F59E0B")
        #expect(try container.mainContext.fetchCount(FetchDescriptor<Core.Tag>()) == 1)
    }

    @Test func unmergedCopiesPickTheOneDuplicateRepairKeeps() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let newer = Core.Tag(name: "home")
        newer.createdAt = .now
        let older = Core.Tag(name: "home")
        older.createdAt = .now.addingTimeInterval(-60)
        container.mainContext.insert(newer)
        container.mainContext.insert(older)
        #expect(Core.Tag.named("home", in: container.mainContext) === older)
    }

    // MARK: - Tagging

    /// Helix's picker changed only the item's list: the tag never knew, and nothing was touched.
    @Test func togglingSetsBothSidesAndTouchesTheItem() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Plan")
        let task = UserTask(title: "Pack")
        let tag = Core.Tag(name: "trip")
        container.mainContext.insert(note)
        container.mainContext.insert(task)
        container.mainContext.insert(tag)
        let before = Date.distantPast
        note.updatedAt = before
        task.updatedAt = before

        for item: any Taggable in [note, task] { item.toggleTag(tag) }
        #expect(note.hasTag(tag) && task.hasTag(tag))
        #expect((tag.notes ?? []).contains { $0 === note })
        #expect((tag.tasks ?? []).contains { $0 === task })
        #expect(note.updatedAt > before && task.updatedAt > before)

        note.toggleTag(tag)
        #expect(!note.hasTag(tag))
        #expect(!(tag.notes ?? []).contains { $0 === note })
    }

    @Test func liveTagsLeaveOutTheTrashAndSortByName() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Plan")
        container.mainContext.insert(note)
        for name in ["work", "art", "old"] {
            let tag = Core.Tag(name: name)
            container.mainContext.insert(tag)
            note.addTag(tag)
            if name == "old" { tag.moveToTrash() }
        }
        #expect(note.liveTags.map(\.name) == ["art", "work"])
    }
}
