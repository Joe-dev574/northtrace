import Foundation
import SwiftData
import Testing
@testable import Core

@MainActor
struct NoteEditorSessionTests {

    private let mac = DeviceIdentity(id: "mac", name: "Mac")
    private let phone = DeviceIdentity(id: "phone", name: "iPhone")

    private func draft(_ words: String, pictures: Set<UUID> = []) -> NoteEditorSession.Draft {
        NoteEditorSession.Draft(content: "body:" + words, plainText: words, pictureIDs: pictures)
    }

    // MARK: - Saving

    @Test func savingStampsTheEditWithThisDevice() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Plan")
        container.mainContext.insert(note)
        let session = NoteEditorSession(note: note, context: container.mainContext, device: mac, shownPictures: [])
        session.textChanged(draft("Hello"))
        #expect(session.hasUnsavedEdits)
        session.save()
        #expect(note.content == "body:Hello")
        #expect(note.plainText == "Hello")
        #expect(note.contentEditedByDeviceID == "mac")
        #expect(!session.hasUnsavedEdits)
        #expect(!session.saveFailed)
    }

    @Test func typingSavesAfterAPauseAndOnlyTheLastText() async throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Plan")
        container.mainContext.insert(note)
        let session = NoteEditorSession(note: note, context: container.mainContext, device: mac, shownPictures: [],
                                        saveDelay: .milliseconds(30))
        session.textChanged(draft("Hel"))
        session.textChanged(draft("Hello"))
        #expect(note.content.isEmpty)               // nothing saved while typing
        // Other tests share the main actor, so wait for the save rather than a fixed time.
        for _ in 0..<40 where session.hasUnsavedEdits {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(note.plainText == "Hello")
    }

    @Test func aTrashedNoteIsNotSaved() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Gone")
        container.mainContext.insert(note)
        note.moveToTrash()
        let session = NoteEditorSession(note: note, context: container.mainContext, device: mac, shownPictures: [])
        session.textChanged(draft("Late"))
        session.save()
        #expect(note.content.isEmpty)
    }

    @Test func theTitleCanFollowTheFirstLine() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Old")
        container.mainContext.insert(note)
        let session = NoteEditorSession(note: note, context: container.mainContext, device: mac, shownPictures: [])
        session.titleFollowsFirstLine = true
        session.textChanged(draft("\n  ## Launch day\nDetails"))
        session.save()
        #expect(note.title == "Launch day")
    }

    // MARK: - Pictures

    /// Helix deleted every picture that wasn't a marker in the text, Markdown notes' and
    /// shelf pictures included; here only pictures taken out here go, and only to the Trash.
    @Test func onlyPicturesTakenOutHereGoToTheTrashAndUndoBringsThemBack() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Trip")
        container.mainContext.insert(note)
        let kept = note.addFile(Data([1]), filename: "kept.png")
        let removed = note.addFile(Data([2]), filename: "removed.png")
        let shelf = note.addFile(Data([3]), filename: "shelf.png")   // never in the text
        let session = NoteEditorSession(note: note, context: container.mainContext, device: mac,
                                        shownPictures: [kept.id, removed.id])

        session.textChanged(draft("Trip", pictures: [kept.id]))
        session.save()
        #expect(removed.isInTrash)
        #expect(!kept.isInTrash)
        #expect(!shelf.isInTrash)

        session.textChanged(draft("Trip", pictures: [kept.id, removed.id]))   // Undo put it back
        session.save()
        #expect(!removed.isInTrash)
    }

    // MARK: - Changes made elsewhere

    @Test func anotherDevicesEditShowsQuietlyWhenNothingIsUnsaved() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Plan")
        container.mainContext.insert(note)
        note.edit(markdown: "First", by: mac)
        let session = NoteEditorSession(note: note, context: container.mainContext, device: mac, shownPictures: [])
        note.edit(markdown: "From the phone", by: phone, at: .now.addingTimeInterval(1))
        #expect(session.noteChangedElsewhere() == .showNewVersion)
        #expect(session.conflict == nil)
        // Its own save coming back isn't a change.
        session.textChanged(draft("Mine"))
        session.save()
        #expect(session.noteChangedElsewhere() == .none)
    }

    @Test func aConflictStopsSavingUntilThePersonChooses() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Plan")
        container.mainContext.insert(note)
        note.edit(markdown: "First", by: mac)
        let session = NoteEditorSession(note: note, context: container.mainContext, device: mac, shownPictures: [])
        session.textChanged(draft("Typed here"))
        note.edit(markdown: "From the phone", by: phone, at: .now.addingTimeInterval(1))

        guard case .conflict(let name, _) = session.noteChangedElsewhere() else { Issue.record("no conflict"); return }
        #expect(name == "iPhone")
        #expect(session.conflict?.deviceName == "iPhone")
        session.save()
        #expect(note.plainText == "From the phone")   // the other version isn't overwritten

        let copy = try #require(session.keepMine())
        #expect(note.plainText == "Typed here")
        #expect(copy.plainText == "From the phone")
        #expect(session.conflict == nil)
    }

    @Test func showingTheNewVersionDropsWhatsUnsaved() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Plan")
        container.mainContext.insert(note)
        let session = NoteEditorSession(note: note, context: container.mainContext, device: mac, shownPictures: [])
        session.textChanged(draft("Typed here"))
        note.edit(markdown: "From the phone", by: phone, at: .now.addingTimeInterval(1))
        session.noteChangedElsewhere()
        session.showNewVersion()
        #expect(!session.hasUnsavedEdits)
        #expect(session.conflict == nil)
        session.save()
        #expect(note.plainText == "From the phone")
    }

    // MARK: - Titles

    @Test func titlesComeFromTheFirstLineWithWords() {
        #expect(NoteTitle.fromFirstLine(of: "\n\n  Plan for May  \nMore") == "Plan for May")
        #expect(NoteTitle.fromFirstLine(of: "# Heading") == "Heading")
        #expect(NoteTitle.fromFirstLine(of: "#hashtag stays") == "#hashtag stays")
        #expect(NoteTitle.fromFirstLine(of: "") == "")
        #expect(NoteTitle.fromFirstLine(of: String(repeating: "a", count: 200)).count == 120)
    }
}

@MainActor
struct NoteEditorSessionRegistryTests {

    /// Sharing and printing read the note, and typing is saved only after a pause.
    @Test func openEditsAreSavedBeforeTheNoteIsRead() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Plan")
        let other = Note(title: "Other")
        container.mainContext.insert(note)
        container.mainContext.insert(other)
        let device = DeviceIdentity(id: "mac", name: "Mac")
        let session = NoteEditorSession(note: note, context: container.mainContext, device: device, shownPictures: [])
        let otherSession = NoteEditorSession(note: other, context: container.mainContext, device: device, shownPictures: [])
        session.textChanged(.init(content: "body:Latest", plainText: "Latest", pictureIDs: []))
        otherSession.textChanged(.init(content: "body:Elsewhere", plainText: "Elsewhere", pictureIDs: []))

        NoteEditorSession.saveOpenEdits(of: note.id)
        #expect(note.plainText == "Latest")
        #expect(otherSession.hasUnsavedEdits)          // another note's editor is left alone
    }
}

@MainActor
struct NoteEditorSessionWindowsTests {

    /// The same note open in two windows on one Mac: neither may quietly overwrite the other.
    @Test func anotherWindowsSaveIsShownOrRaisesTheBanner() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Plan")
        container.mainContext.insert(note)
        let mac = DeviceIdentity(id: "mac", name: "Mac")
        let first = NoteEditorSession(note: note, context: container.mainContext, device: mac, shownPictures: [])
        let second = NoteEditorSession(note: note, context: container.mainContext, device: mac, shownPictures: [])

        first.textChanged(.init(content: "body:One", plainText: "One", pictureIDs: []))
        first.save(at: .now.addingTimeInterval(1))
        #expect(first.noteChangedElsewhere() == .none)              // its own save
        #expect(second.noteChangedElsewhere() == .showNewVersion)  // nothing typed there: reload

        second.textChanged(.init(content: "body:Two", plainText: "Two", pictureIDs: []))
        first.textChanged(.init(content: "body:Three", plainText: "Three", pictureIDs: []))
        first.save(at: .now.addingTimeInterval(2))
        guard case .conflict = second.noteChangedElsewhere() else { Issue.record("no banner"); return }
        second.save()
        #expect(note.plainText == "Three")                          // not overwritten while the banner shows
    }
}
