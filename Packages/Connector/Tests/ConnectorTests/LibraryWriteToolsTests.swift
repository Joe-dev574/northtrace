//
//  LibraryWriteToolsTests.swift
//  ConnectorTests
//
//  The note, task and Trash write tools (Phase 9, file 103) against an in-memory store: never
//  the real one. Ported from Helix 1's HelixConnectorNoteToolsTests.
//

import Core
import Editor
import Foundation
import SwiftData
import Testing
@testable import Connector

@MainActor
struct LibraryWriteToolsTests {

    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private let device = DeviceIdentity(id: "test-mac", name: "Test")
    private var toolbox: NorthTraceToolbox { NorthTraceToolbox(context: context, device: device) }

    init() throws {
        container = try CoreSchema.makeInMemoryContainer()
    }

    @discardableResult
    private func call(_ name: String, _ arguments: [String: Any] = [:]) throws -> String {
        try toolbox.call(name, arguments: arguments)
    }

    private func all<T: PersistentModel>(_ type: T.Type) -> [T] {
        (try? context.fetch(FetchDescriptor<T>())) ?? []
    }

    private func refused(_ name: String, _ arguments: [String: Any]) -> String? {
        do {
            try call(name, arguments)
            return nil
        } catch let error as ConnectorToolError {
            return error.message
        } catch {
            return "\(error)"
        }
    }

    private func richNote(_ body: AttributedString) -> Note {
        let note = Note.makeNew(type: .compose, context: context)
        note.title = "Rich"
        let stored = NoteBodyCodec.stored(body)
        note.edit(content: stored.content, plainText: stored.plainText, by: device)
        return note
    }

    @Test func markdownNotesKeepTheirTextAndRichNotesStoreTheirMeaning() throws {
        try call("create_note", ["title": "Ideas", "text": "# Heading\n- one"])
        let markdown = try #require(all(Note.self).first { $0.title == "Ideas" })
        #expect(markdown.type == .note)
        #expect(markdown.content == "# Heading\n- one")
        try call("create_note", ["title": "Letter", "text": "Dear Sam", "type": "compose"])
        let rich = try #require(all(Note.self).first { $0.title == "Letter" })
        #expect(rich.plainText == "Dear Sam")
        #expect(rich.content.hasPrefix("{"))
        #expect(rich.contentEditedByDeviceID == device.id)
    }

    @Test func appendingKeepsTheTextAndARichNotesFormattingAndPictures() throws {
        let markdown = Note.makeNew(type: .note, context: context)
        markdown.edit(markdown: "First\n\n", by: device)
        try call("append_to_note", ["id": markdown.id.uuidString, "text": "Second"])
        #expect(markdown.content == "First\n\nSecond")

        var bold = AttributedString("Bold")
        bold.inlinePresentationIntent = .stronglyEmphasized
        let picture = UUID()
        let rich = richNote(bold + AttributedString("\n") + NoteBodyCodec.pictureAnchor(picture))
        try call("append_to_note", ["id": rich.id.uuidString, "text": "More"])
        #expect(rich.plainText.hasSuffix("More"))
        #expect(NoteBodyCodec.pictureIDs(in: NoteBodyCodec.decode(rich.content)) == [picture])
        #expect(NoteBodyEdits.formatting(in: rich.content) == [.bold])
    }

    @Test func anOpenNoteSavesWhatsTypedFirstThenReloadsGroksText() throws {
        let note = Note.makeNew(type: .note, context: context)
        note.edit(markdown: "Saved", by: device)
        let session = NoteEditorSession(note: note, context: context, device: device, shownPictures: [])
        session.textChanged(.init(content: "Typed", plainText: "Typed", pictureIDs: []))
        try call("append_to_note", ["id": note.id.uuidString, "text": "From Grok"])
        #expect(note.content == "Typed\n\nFrom Grok")
        #expect(session.noteChangedElsewhere() == .showNewVersion)
    }

    @Test func replacingARichNotesTextIsRefusedWhileItShowsPictures() throws {
        let rich = richNote(AttributedString("Words\n") + NoteBodyCodec.pictureAnchor(UUID()))
        let message = refused("update_note", ["id": rich.id.uuidString, "text": "New", "discard_formatting": true])
        #expect(message?.contains("1 picture") == true)
        #expect(rich.plainText == "Words\n")
    }

    @Test func replacingFormattedRichTextNeedsAgreementAndPlainNotesDont() throws {
        var heading = AttributedString("Plan")
        heading.presentationIntent = PresentationIntent(.header(level: 1), identity: 1)
        let rich = richNote(heading)
        #expect(refused("update_note", ["id": rich.id.uuidString, "text": "New"])?.contains("headings") == true)
        try call("update_note", ["id": rich.id.uuidString, "text": "New", "discard_formatting": true])
        #expect(rich.plainText == "New")
        let plain = richNote(AttributedString("Just words"))
        try call("update_note", ["id": plain.id.uuidString, "text": "Other words"])
        #expect(plain.plainText == "Other words")
    }

    @Test func notesInTheTrashCantBeEditedAndTheTrashCanBeUndone() throws {
        let note = Note.makeNew(type: .note, context: context)
        try call("move_to_trash", ["kind": "note", "id": note.id.uuidString])
        #expect(note.isInTrash)
        #expect(refused("append_to_note", ["id": note.id.uuidString, "text": "Hi"])?.contains("in the Trash") == true)
        note.restore()
        try call("update_note", ["id": note.id.uuidString, "title": "Back"])
        #expect(note.title == "Back")
    }

    @Test func tasksAreCreatedEditedCompletedAndTrashed() throws {
        let project = try #require(Project.makeNew(titled: "Home", context: context))
        try call("create_task", ["title": "Call", "due": "2026-12-01 09:30", "priority": "high", "flagged": true])
        let task = try #require(all(UserTask.self).first)
        let due = try #require(task.dueDate)
        #expect(Calendar.current.component(.hour, from: due) == 9)
        #expect(task.priority == .high)
        #expect(task.isFlagged)
        try call("update_task", ["id": task.id.uuidString, "due": "2026-12-02", "project_id": project.id.uuidString])
        #expect(task.dueDate.map { Calendar.current.component(.hour, from: $0) } == DueDateParser.defaultHour)
        #expect(task.project === project)
        #expect(project.tasks?.contains { $0 === task } == true)
        try call("update_task", ["id": task.id.uuidString, "due": "", "project_id": ""])
        #expect(task.dueDate == nil)
        #expect(project.tasks?.contains { $0 === task } == false)
        try call("set_task_done", ["id": task.id.uuidString])
        #expect(task.isCompleted)
        try call("move_to_trash", ["kind": "task", "id": task.id.uuidString])
        #expect(task.isInTrash)
    }

    @Test func aTaskForANoteIsLinkedBothWaysAndTakesItsProject() throws {
        let project = try #require(Project.makeNew(titled: "Home", context: context))
        let note = Note.makeNew(type: .note, project: project, context: context)
        try call("create_task", ["title": "Follow up", "note_id": note.id.uuidString])
        let task = try #require(all(UserTask.self).first)
        #expect(task.project === project)
        #expect(task.linkedNotes?.contains { $0 === note } == true)
        #expect(note.linkedTasks?.contains { $0 === task } == true)
    }

    @Test func badTaskInputCreatesNothing() {
        #expect(refused("create_task", ["title": "Call", "due": "next week"])?.contains("2026-12-01") == true)
        #expect(refused("create_task", ["title": "Call", "due": "2026-02-30"]) != nil)
        #expect(refused("create_task", ["title": "Call", "priority": "extreme"])?.contains("urgent") == true)
        #expect(refused("create_task", ["title": "  "]) != nil)
        #expect(all(UserTask.self).isEmpty)
    }
}
