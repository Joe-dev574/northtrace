import Foundation
import SwiftData
import Testing
@testable import Core

struct SyncResolverLinkTests {

    @Test func aLinkCarriesTheIdAndSurvivesARename() throws {
        let note = Note(title: "Roadmap")
        let url = try #require(SyncResolver.link(toNote: note.id))
        #expect(url.absoluteString == "northtrace://note/\(note.id.uuidString)")
        note.title = "Roadmap 2027"
        #expect(SyncResolver.noteID(from: url) == note.id)
    }

    @Test func otherLinksArentNoteLinks() throws {
        #expect(SyncResolver.noteID(from: try #require(URL(string: "https://example.com/note/x"))) == nil)
        #expect(SyncResolver.noteID(from: try #require(URL(string: "northtrace://task/\(UUID().uuidString)"))) == nil)
        #expect(SyncResolver.noteID(from: try #require(URL(string: "northtrace://note/not-an-id"))) == nil)
    }

    @Test func aTypedTitleResolvesIgnoringCaseAccentsAndSpaces() {
        let cafe = Note(title: "Café plans")
        #expect(SyncResolver.resolve(title: "  cafe PLANS ", in: [cafe]) == .note(cafe.id))
        #expect(SyncResolver.resolve(title: "Tea plans", in: [cafe]) == .notFound)
        #expect(SyncResolver.resolve(title: "   ", in: [cafe]) == .notFound)
    }

    /// Helix linked by title, so two notes with one title were ambiguous without anyone knowing.
    @Test func twoNotesWithOneTitleAreAmbiguousOldestFirst() {
        let older = Note(title: "Ideas"), newer = Note(title: "ideas")
        older.createdAt = Date(timeIntervalSince1970: 1)
        newer.createdAt = Date(timeIntervalSince1970: 2)
        #expect(SyncResolver.resolve(title: "Ideas", in: [newer, older]) == .ambiguous([older.id, newer.id]))
    }

    @Test func trashedNotesNeverMatch() {
        let trashed = Note(title: "Old"), live = Note(title: "Old")
        trashed.moveToTrash()
        #expect(SyncResolver.resolve(title: "Old", in: [trashed, live]) == .note(live.id))
    }
}

struct DuplicateTitleTests {

    private func note(_ title: String, created: TimeInterval) -> Note {
        let note = Note(title: title)
        note.createdAt = Date(timeIntervalSince1970: created)
        return note
    }

    @Test func groupsLiveNotesSharingATitle() {
        let a = note("Plan", created: 1), b = note("plan ", created: 2), c = note("Other", created: 3)
        let trashed = note("Other", created: 4)
        trashed.moveToTrash()
        let groups = SyncResolver.duplicateTitleGroups(in: [b, c, a, trashed, note("", created: 5), note("", created: 6)])
        #expect(groups.map { $0.map(\.id) } == [[a.id, b.id]])
    }

    @Test func suggestsTheNextFreeNumberAndKeepsTheOldest() {
        let a = note("Plan", created: 1), b = note("Plan", created: 2), c = note("Plan", created: 3)
        let existing = note("Plan 2", created: 4)
        let all = [a, b, c, existing]
        let group = SyncResolver.duplicateTitleGroups(in: all).first { $0.first === a } ?? []
        let renames = SyncResolver.suggestedTitles(for: group, allNotes: all)
        #expect(renames.map(\.id) == [b.id, c.id])
        #expect(renames.map(\.title) == ["Plan 3", "Plan 4"])
        #expect(a.title == "Plan")   // nothing is renamed until the person accepts
    }
}

struct RemoteChangeTests {

    private let mac = DeviceIdentity(id: "mac", name: "Studio Mac")
    private let laptop = DeviceIdentity(id: "laptop", name: "MacBook")

    @Test func theDeviceIdIsStableForAnInstall() throws {
        let defaults = try #require(UserDefaults(suiteName: "DeviceIdentityTests"))
        defaults.removePersistentDomain(forName: "DeviceIdentityTests")
        let first = DeviceIdentity.load(defaults: defaults, name: "Mac")
        let again = DeviceIdentity.load(defaults: defaults, name: "Mac (renamed)")
        #expect(first.id == again.id)
        #expect(again.name == "Mac (renamed)")
        defaults.removePersistentDomain(forName: "DeviceIdentityTests")
    }

    @Test func editingRecordsTheDeviceAndTime() {
        let note = Note(title: "x")
        let date = Date(timeIntervalSince1970: 500)
        note.edit(markdown: "Hello", by: mac, at: date)
        #expect(note.content == "Hello")
        #expect(note.contentEditedAt == date)
        #expect(note.contentEditedByDeviceID == "mac")
        #expect(note.updatedAt == date)
    }

    @Test func nothingChangedMeansNothingToDo() {
        let note = Note(title: "x")
        note.edit(markdown: "A", by: mac)
        let base = SyncResolver.EditBase(note: note)
        #expect(SyncResolver.remoteChange(base: base, note: note, thisDevice: mac, hasUnsavedEdits: true) == .none)
    }

    @Test func ourOwnSaveComingBackIsNotAConflict() {
        let note = Note(title: "x")
        note.edit(markdown: "A", by: laptop, at: Date(timeIntervalSince1970: 1))
        let base = SyncResolver.EditBase(note: note)
        note.edit(markdown: "B", by: mac, at: Date(timeIntervalSince1970: 2))
        #expect(SyncResolver.remoteChange(base: base, note: note, thisDevice: mac, hasUnsavedEdits: true) == .none)
    }

    @Test func anotherDevicesEditShowsQuietlyWhenNothingIsUnsaved() {
        let note = Note(title: "x")
        note.edit(markdown: "A", by: mac, at: Date(timeIntervalSince1970: 1))
        let base = SyncResolver.EditBase(note: note)
        note.edit(markdown: "B", by: laptop, at: Date(timeIntervalSince1970: 2))
        #expect(SyncResolver.remoteChange(base: base, note: note, thisDevice: mac, hasUnsavedEdits: false) == .showNewVersion)
    }

    @Test func anotherDevicesEditOverUnsavedTypingIsAConflict() {
        let note = Note(title: "x")
        note.edit(markdown: "A", by: mac, at: Date(timeIntervalSince1970: 1))
        let base = SyncResolver.EditBase(note: note)
        let theirs = Date(timeIntervalSince1970: 2)
        note.edit(markdown: "B", by: laptop, at: theirs)
        #expect(SyncResolver.remoteChange(base: base, note: note, thisDevice: mac, hasUnsavedEdits: true)
                == .conflict(deviceName: "MacBook", editedAt: theirs))
    }

    @Test func keepMineSavesTheirVersionAsACopy() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let folder = Folder(name: "Work")
        let tag = Tag(name: "draft")
        let note = Note(title: "Roadmap")
        context.insert(folder)
        context.insert(tag)
        context.insert(note)
        note.file(in: folder)
        note.addTag(tag)
        note.edit(content: "Their body", plainText: "Their text", by: laptop)

        let copy = note.keepMine("My body", plainText: "My text", by: mac)
        #expect(note.content == "My body")
        #expect(note.plainText == "My text")
        #expect(note.contentEditedByDeviceID == "mac")
        #expect(copy.content == "Their body")
        #expect(copy.plainText == "Their text")
        #expect(copy.contentEditedByDeviceName == "MacBook")
        #expect(copy.title == "Roadmap (from MacBook)")
        #expect(copy.folder === folder)
        #expect(copy.tags?.first === tag)
        #expect(try context.fetchCount(FetchDescriptor<Note>()) == 2)
    }
}
