import Foundation
import SwiftData
import Testing
@testable import Core

struct NoteTypeTests {

    /// Raw values are stored; renaming one would change what existing notes read as.
    @Test func storedRawValuesNeverChange() {
        #expect(NoteType.allCases.map(\.rawValue) == ["compose", "brainstorm", "note"])
    }

    @Test func onlyComposeIsRichText() {
        #expect(NoteType.compose.isMarkdown == false)
        #expect(NoteType.brainstorm.isMarkdown)
        #expect(NoteType.note.isMarkdown)
    }

    @Test func namesAndIconsAreFilledInAndUnique() {
        let names = NoteType.allCases.map(\.displayName)
        let icons = NoteType.allCases.map(\.icon)
        #expect(Set(names).count == 3 && Set(icons).count == 3)
        #expect(names.allSatisfy { !$0.isEmpty })
    }
}

struct NoteTests {

    /// Helix's stored default (.update) disagreed with its init default (.compose).
    @Test func defaultTypeIsComposeEverywhere() {
        #expect(Note(title: "a").type == .compose)
        #expect(Note(title: "a").typeRawValue == NoteType.defaultType.rawValue)
    }

    @Test func typeCanBeQueried() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        context.insert(Note(title: "rich"))
        context.insert(Note(title: "md", type: .brainstorm))
        try context.save()
        let markdownRaw = NoteType.brainstorm.rawValue
        let found = try context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.typeRawValue == markdownRaw }))
        #expect(found.map(\.title) == ["md"])
    }

    /// The day key ignores the person's date format and language.
    @Test func dailyKeyIsAFixedFormatDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Chicago"))
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 5, hour: 23)))
        #expect(Note.dailyKey(for: day, calendar: calendar) == "2026-11-05")
    }

    @Test func makingADailyNoteMakesItMarkdown() {
        let note = Note(title: "Thursday")
        note.makeDailyNote(for: .now)
        #expect(note.isDailyNote)
        #expect(note.type == .note)
    }

    @Test func theWordsAreStoredWithTheBody() {
        let device = DeviceIdentity(id: "mac", name: "Mac")
        let note = Note(title: "a")
        note.edit(content: "{\"version\":1}", plainText: "Ship the beta", by: device)
        #expect(note.content == "{\"version\":1}")
        #expect(note.plainText == "Ship the beta")

        let markdown = Note(title: "b", type: .note)
        markdown.edit(markdown: "# Plan\nShip it", by: device)
        #expect(markdown.plainText == markdown.content)
    }

    /// A change to the words alone (the same body, re-read) still counts as an edit.
    @Test func changedWordsAloneAreAnEdit() {
        let device = DeviceIdentity(id: "mac", name: "Mac")
        let note = Note(title: "a")
        note.edit(content: "body", plainText: "old", by: device, at: Date(timeIntervalSince1970: 1))
        note.edit(content: "body", plainText: "new", by: device, at: Date(timeIntervalSince1970: 2))
        #expect(note.plainText == "new")
        #expect(note.contentEditedAt == Date(timeIntervalSince1970: 2))
    }

    /// Search runs in the store, on the words, never on the encoded body.
    @Test func searchFiltersInTheStoreByWords() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let device = DeviceIdentity(id: "mac", name: "Mac")
        let match = Note(title: "Launch")
        let other = Note(title: "Other")
        context.insert(match)
        context.insert(other)
        match.edit(content: "{\"text\":\"…\"}", plainText: "Ship the beta soon", by: device)
        other.edit(content: "{\"text\":\"beta\"}", plainText: "Nothing here", by: device)
        try context.save()

        let query = "BETA"
        let found = try context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.plainText.localizedStandardContains(query) }))
        #expect(found.map(\.title) == ["Launch"])
    }

    @Test func pinSurvivesTheTrash() {
        let note = Note(title: "a")
        note.isPinned = true
        note.moveToTrash()
        note.restore()
        #expect(note.isPinned)
    }

    @Test func filingSetsBothSidesAndMovesCleanly() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let inbox = Folder(name: "Inbox")
        let work = Folder(name: "Work")
        let note = Note(title: "Plan")
        [inbox, work].forEach(context.insert)
        context.insert(note)

        note.file(in: inbox)
        #expect(note.folder === inbox && inbox.notes?.count == 1)
        note.file(in: work)
        try context.save()
        #expect(inbox.notes?.isEmpty == true)
        #expect(work.notes?.count == 1)
    }

    @Test func tagsLinkBothWaysWithoutDuplicates() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let note = Note(title: "Plan")
        let swift = Tag(name: "Swift")
        context.insert(note)
        context.insert(swift)

        note.addTag(swift)
        note.addTag(swift)
        try context.save()
        #expect(note.tags?.count == 1)
        #expect(swift.notes?.count == 1)

        note.removeTag(swift)
        #expect(note.tags?.isEmpty == true)
        #expect(swift.notes?.isEmpty == true)
    }

    /// Purging a note purges its pictures; purging a folder only unfiles its notes.
    @Test func deleteRules() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let folder = Folder(name: "Old")
        let note = Note(title: "Has a picture")
        let picture = NoteAttachment(filename: "a.png", mimeType: "image/png", data: Data([1]))
        [folder].forEach(context.insert)
        context.insert(note)
        context.insert(picture)
        note.file(in: folder)
        note.attach(picture)
        try context.save()

        context.delete(folder)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<Note>()) == 1)
        #expect(note.folder == nil)

        context.delete(note)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<NoteAttachment>()) == 0)
    }

    // MARK: - Tasks from checklist items

    @Test func aChecklistItemBecomesALinkedTaskInTheNotesProject() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = Project(title: "Launch")
        let note = Note(title: "Plan")
        context.insert(project)
        context.insert(note)
        note.assign(to: project)

        let task = try #require(note.makeTask(titled: "  Call the printer  "))
        #expect(task.title == "Call the printer")
        #expect(task.project === project)
        #expect(task.linkedNotes?.contains { $0 === note } == true)
        #expect(note.linkedTasks?.contains { $0 === task } == true)
        #expect(try context.fetchCount(FetchDescriptor<UserTask>()) == 1)
    }

    @Test func blankWordsMakeNoTask() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let note = Note(title: "Plan")
        container.mainContext.insert(note)
        #expect(note.makeTask(titled: "   ") == nil)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<UserTask>()) == 0)
    }
}
