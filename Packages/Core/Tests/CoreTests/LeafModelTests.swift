import Foundation
import SwiftData
import Testing
@testable import Core

struct OptionalAppendTests {

    /// The reason the helper exists: `list?.append` on nil silently drops the element.
    @Test func appendCreatesANilList() {
        var list: [Int]? = nil
        list.append(1)
        #expect(list == [1])
    }

    @Test func appendAddsToAnExistingList() {
        var list: [Int]? = [1]
        list.append(2)
        #expect(list == [1, 2])
    }
}

struct SyncedRecordTests {

    @Test func softDeleteAndRestoreUpdateTheTimestamps() {
        let tag = Tag(name: "Swift")
        let deletedAt = Date(timeIntervalSince1970: 1_000)
        tag.moveToTrash(at: deletedAt)
        #expect(tag.isInTrash)
        #expect(tag.updatedAt == deletedAt)

        let restoredAt = Date(timeIntervalSince1970: 2_000)
        tag.restore(at: restoredAt)
        #expect(!tag.isInTrash)
        #expect(tag.updatedAt == restoredAt)
    }

    @Test func everyRecordGetsItsOwnID() {
        #expect(Tag(name: "a").id != Tag(name: "a").id)
    }
}

struct TagTests {

    @Test func namesAreTrimmedAndLowerCased() {
        #expect(Tag(name: "  Swift UI \n").name == "swift ui")
    }

    /// Helix normalised only in init, so a rename could store "Swift" beside "swift".
    @Test func renameNormalisesToo() {
        let tag = Tag(name: "swift")
        tag.rename(to: " SWIFT ")
        #expect(tag.name == "swift")
    }

    @Test func colourIsStoredStrictlyOrNotAtAll() {
        #expect(Tag(name: "a", colorHex: "#3b82f6").colorHex == "#3B82F6")
        #expect(Tag(name: "a", colorHex: "#123").colorHex == nil)

        let tag = Tag(name: "a", colorHex: "#3B82F6")
        #expect(tag.setColor(hex: "nope") == false)
        #expect(tag.colorHex == "#3B82F6")
        #expect(tag.setColor(hex: nil))
        #expect(tag.colorHex == nil)
    }
}

struct FolderTests {

    @Test func movingSetsBothSidesWithoutDuplicates() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let work = Folder(name: "Work")
        let home = Folder(name: "Home")
        let child = Folder(name: "Plans")
        context.insert(work)
        context.insert(home)
        context.insert(child)

        #expect(child.move(to: work))
        #expect(child.parent === work)
        #expect(work.children?.count == 1)

        #expect(child.move(to: home))
        #expect(work.children?.isEmpty == true)
        #expect(home.children?.count == 1)
        try context.save()
        #expect(home.children?.count == 1)
    }

    @Test func aFolderCannotGoInsideItself() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let top = Folder(name: "Top")
        let middle = Folder(name: "Middle")
        context.insert(top)
        context.insert(middle)
        middle.move(to: top)

        #expect(top.move(to: top) == false)
        #expect(top.move(to: middle) == false)
        #expect(top.parent == nil)
    }

    /// A loop merged by sync (each folder under the other) must not hang the walk.
    @Test func isDescendantStopsOnALoopFromSync() {
        let a = Folder(name: "A")
        let b = Folder(name: "B")
        a.parent = b
        b.parent = a
        #expect(a.isDescendant(of: a))
        #expect(!a.isDescendant(of: Folder(name: "elsewhere")))
    }

    @Test func sortedChildrenSkipsTheTrashAndSortsNaturally() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let parent = Folder(name: "Parent")
        context.insert(parent)
        for name in ["Folder 10", "Folder 2", "Old"] {
            let child = Folder(name: name)
            context.insert(child)
            child.move(to: parent)
        }
        parent.children?.first { $0.name == "Old" }?.moveToTrash()

        #expect(parent.sortedChildren.map(\.name) == ["Folder 2", "Folder 10"])
    }
}

struct NoteAttachmentTests {

    @Test func recognisesImagesAndPDFsCaseInsensitively() {
        #expect(NoteAttachment(filename: "a.png", mimeType: "image/PNG", data: Data()).isImage)
        #expect(NoteAttachment(filename: "a.pdf", mimeType: "Application/PDF", data: Data()).isPDF)
        #expect(!NoteAttachment(filename: "a.txt", mimeType: "text/plain", data: Data()).isImage)
    }

    @Test func savesInAStore() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        context.insert(NoteAttachment(filename: "a.png", mimeType: "image/png", data: Data([1, 2, 3])))
        try context.save()
        let saved = try context.fetch(FetchDescriptor<NoteAttachment>())
        #expect(saved.first?.data == Data([1, 2, 3]))
    }
}
