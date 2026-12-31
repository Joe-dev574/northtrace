//
//  NoteBodyEditor.swift
//  north_trace
//
//  Phase 5, file 67 (split from Helix 1's NoteEditorView.swift): the note's body, in the editor
//  for its format, wired to the note's `NoteEditorSession`. Changes from Helix:
//  - Each format keeps its own draft (rich text as `AttributedString`, Markdown as text) and
//    hands the session what to store; Helix kept one string that was RTF or Markdown depending
//    on the type, and converted it whenever the type changed.
//  - "Show the new version" and a quiet change from another device reload the draft from the
//    note (`reload`); Helix reloaded over the person's typing.
//  - Markdown notes use the Markdown editor (`MarkdownTextView`, file 71), which styles the
//    Markdown as it's typed (decision C7CC4A61), and the same formatting toolbar as rich text
//    (file 72): each command becomes a Markdown edit.
//  - Ported from Helix 1's NoteDueDateParsing.swift (file 74): shortly after typing stops, the
//    draft's lines go to the screen (`taskLines`), which proposes the tasks found in them
//    (`NoteTaskExtractor`, file 78). Helix had first turned such lines into real tasks and
//    reminders 2 seconds after typing stopped, half-typed lines included.
//

import Core
import Design
import Editor
import SwiftData
import SwiftUI

struct NoteBodyEditor: View {
    let note: Note
    let session: NoteEditorSession
    let controller: NoteEditorController
    /// Changes when the draft must be read again from the note (another device's version).
    let reloads: Int
    /// The words in the draft, for the status bar.
    @Binding var plainText: String
    /// The draft's lines, read shortly after typing stops, for the tasks found in the note.
    @Binding var taskLines: [NoteTaskExtractor.Line]

    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router

    @State private var richText: AttributedString
    @State private var markdown: String

    init(note: Note, session: NoteEditorSession, controller: NoteEditorController, reloads: Int,
         plainText: Binding<String>, taskLines: Binding<[NoteTaskExtractor.Line]>) {
        self.note = note
        self.session = session
        self.controller = controller
        self.reloads = reloads
        _plainText = plainText
        _taskLines = taskLines
        _richText = State(initialValue: note.type.isMarkdown ? AttributedString() : NoteBodyCodec.decode(note.content))
        _markdown = State(initialValue: note.type.isMarkdown ? note.content : "")
    }

    var body: some View {
        Group {
            if note.type.isMarkdown {
                MarkdownTextView(text: $markdown, controller: controller,
                                 openLink: { router.openNoteLink($0) },
                                 suggestNotes: { note.linkSuggestions(for: $0, in: context) })
                    .onChange(of: markdown) { _, text in markdownChanged(text) }
            } else {
                NoteTextView(text: $richText, noteID: note.id, pictures: note.pictureSource, controller: controller,
                             openLink: { router.openNoteLink($0) },
                             suggestNotes: { note.linkSuggestions(for: $0, in: context) })
                    .onChange(of: richText) { _, text in richTextChanged(text) }
            }
        }
        .onChange(of: reloads) { reload() }
        .onAppear { plainText = note.plainText }
        // Restarted by every change to the words, so it runs once typing pauses.
        .task(id: plainText) {
            try? await Task.sleep(for: .milliseconds(750))
            guard !Task.isCancelled else { return }
            taskLines = currentLines()
        }
    }

    /// The draft's lines, each knowing whether it's a checklist item (both editors count lines
    /// by line breaks, as `NoteChecklist` and `MarkdownChecklist` do).
    private func currentLines() -> [NoteTaskExtractor.Line] {
        let items = note.type.isMarkdown ? MarkdownChecklist.items(in: markdown) : NoteChecklist.items(in: richText)
        let text = note.type.isMarkdown ? markdown : NoteBodyCodec.plainText(richText)
        let byLine = Dictionary(items.map { ($0.line, $0) }, uniquingKeysWith: { first, _ in first })
        return text.components(separatedBy: "\n").enumerated().map { number, line in
            byLine[number].map { NoteTaskExtractor.Line($0.text, checklist: $0.isTicked) } ?? NoteTaskExtractor.Line(line)
        }
    }

    // MARK: - Handing edits to the session

    private func richTextChanged(_ text: AttributedString) {
        let stored = NoteBodyCodec.stored(text)
        plainText = stored.plainText
        // A reload sets the draft to what the note already holds: nothing to save.
        guard stored.content != note.content else { return }
        session.textChanged(.init(content: stored.content, plainText: stored.plainText,
                                  pictureIDs: Set(NoteBodyCodec.pictureIDs(in: text))))
    }

    private func markdownChanged(_ text: String) {
        plainText = text
        guard text != note.content else { return }
        // Markdown notes show no pictures in their text, so none are ever taken out of it.
        session.textChanged(.init(content: text, plainText: text, pictureIDs: []))
    }

    /// Reads the draft again from the note.
    private func reload() {
        if note.type.isMarkdown {
            markdown = note.content
        } else {
            richText = NoteBodyCodec.decode(note.content)
        }
        plainText = note.plainText
    }
}
