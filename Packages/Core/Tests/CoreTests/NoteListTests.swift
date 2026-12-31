import Foundation
import SwiftData
import Testing
@testable import Core

@MainActor
struct NoteListTests {

    private let mac = DeviceIdentity(id: "mac", name: "Mac")

    /// Stored in the window's settings: never rename them.
    @Test func sortOrderRawValuesAreLocked() {
        #expect(NoteSortOrder.allCases.map(\.rawValue) == ["updated", "created", "title", "manual"])
    }

    @Test func pinnedNotesComeFirstInEveryOrder() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let a = Note(title: "Apple"), b = Note(title: "Banana"), pinned = Note(title: "Zebra")
        [a, b, pinned].forEach(container.mainContext.insert)
        pinned.setPinned(true)
        a.updatedAt = .now.addingTimeInterval(-60)
        b.updatedAt = .now
        for order in NoteSortOrder.allCases {
            #expect(NoteListing.sorted([a, b, pinned], by: order).first === pinned)
        }
        #expect(NoteListing.sorted([a, b, pinned], by: .updated).map(\.title) == ["Zebra", "Banana", "Apple"])
        #expect(NoteListing.sorted([b, a, pinned], by: .title).map(\.title) == ["Zebra", "Apple", "Banana"])
    }

    /// Helix searched the stored RTF, so formatting words matched every rich-text note.
    @Test func theFilterSearchesWordsNotTheStoredBody() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let rich = Note(title: "Letter")
        let project = Project(title: "Café")
        container.mainContext.insert(rich)
        container.mainContext.insert(project)
        rich.edit(content: "{\"fonttbl\": true}", plainText: "Dear Sam, see you soon", by: mac)
        rich.assign(to: project)
        #expect(NoteListing.matching([rich], query: "fonttbl").isEmpty)
        #expect(NoteListing.matching([rich], query: "sam SOON").count == 1)     // every word, any case
        #expect(NoteListing.matching([rich], query: "cafe").count == 1)          // any accents, project title
        #expect(NoteListing.matching([rich], query: "  ").count == 1)
    }

    @Test func thePreviewSkipsTheTitleLineAndMarkdownMarks() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Groceries", type: .note)
        container.mainContext.insert(note)
        note.edit(markdown: "# Groceries\n\n- [ ] Milk\n- [x] Bread\n> Ask Sam", by: mac)
        #expect(NoteListing.preview(of: note) == "Milk Bread Ask Sam")
        #expect(NoteListing.preview(of: note, limit: 4) == "Milk…")
    }

    @Test func draggingRenumbersAndTouchesOnlyNotesThatMoved() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let notes = ["One", "Two", "Three"].map { Note(title: $0) }
        notes.forEach(container.mainContext.insert)
        for (index, note) in notes.enumerated() { note.sortIndex = index; note.updatedAt = .distantPast }
        NoteListing.move(notes, fromOffsets: [2], toOffset: 0)
        #expect(NoteListing.sorted(notes, by: .manual).map(\.title) == ["Three", "One", "Two"])
        NoteListing.move(NoteListing.sorted(notes, by: .manual), fromOffsets: [0], toOffset: 0)   // no change
        #expect(notes.allSatisfy { $0.sortIndex >= 0 })
        let untouched = Note(title: "Same"); untouched.sortIndex = 0; untouched.updatedAt = .distantPast
        container.mainContext.insert(untouched)
        NoteListing.move([untouched], fromOffsets: [0], toOffset: 1)
        #expect(untouched.updatedAt == .distantPast)
    }

    @Test func aNewNoteIsUntitledFiledAndOnTop() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "App")
        let folder = Folder(name: "Specs")
        context.insert(project)
        context.insert(folder)
        folder.assign(to: project)
        let older = Note(title: "Older")
        context.insert(older)
        let note = Note.makeNew(type: .brainstorm, in: folder, context: context)
        #expect(note.title.isEmpty)
        #expect(note.type == .brainstorm)
        #expect(note.folder === folder)
        #expect(note.project === project)                       // the folder's project
        #expect((folder.notes ?? []).contains { $0 === note })   // both sides
        #expect(NoteListing.sorted([older, note], by: .manual).first === note)
    }

    /// Helix copied the text only, so the copy's pictures were still the original's.
    @Test func duplicatingCopiesPicturesTagsAndPlace() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let note = Note(title: "Trip")
        let tag = Core.Tag(name: "travel")
        let folder = Folder(name: "Home")
        [note].forEach(context.insert)
        context.insert(tag)
        context.insert(folder)
        note.addTag(tag)
        note.file(in: folder)
        note.edit(content: "{body}", plainText: "Packing list", by: mac)
        let picture = note.addFile(Data([1, 2]), filename: "map.png")
        let gone = note.addFile(Data([3]), filename: "old.png")
        gone.moveToTrash()

        let (copy, pictures) = note.duplicate(by: mac)
        #expect(copy.title == "Trip copy")
        #expect(copy.plainText == "Packing list")
        #expect(copy.folder === folder)
        #expect((tag.notes ?? []).contains { $0 === copy })
        #expect(copy.liveAttachments.count == 1)
        let copiedID = try #require(pictures[picture.id])
        #expect(copiedID != picture.id)
        #expect(copy.liveAttachments.first?.data == Data([1, 2]))
        #expect(pictures[gone.id] == nil)
    }
}
