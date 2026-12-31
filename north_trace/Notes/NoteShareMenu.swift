//
//  NoteShareMenu.swift
//  north_trace
//
//  Ported from Helix 1's NoteShareMenu.swift (Phase 5, file 69): the Share menu on the note
//  screen's toolbar and on a note's right-click menu, and Print. What it offers is Joseph's
//  choice (2026-11-21): Copy as Plain Text; Share as File in the note's own format (rich text
//  as RTF, or an RTFD package when it has pictures; Markdown notes as .md) or as plain text;
//  and Print…, whose dialog saves a real PDF. Changes from Helix:
//  - Typing that isn't saved yet is saved first (`NoteEditorSession.saveOpenEdits`); Helix
//    shared the last save, up to 1.5 seconds behind what was on screen.
//  - The rich-text file comes from `NoteDocument` (Editor), so pictures travel with their own
//    bytes in an RTFD package. Helix wrote plain RTF, which can't hold pictures, and its "PDF"
//    was the Markdown text typeset in 12-point type.
//  - The title goes above the text only when the text doesn't already start with it
//    (`NoteExport`), and never with Helix's block of English metadata labels.
//  Dropped: Copy as Markdown and Copy as JSON, and HTML and JSON files. Copy as Markdown for
//  rich-text notes waits for file 72's decision on note formats.
//

import AppKit
import Core
import Editor
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct NoteShareMenu: View {
    let note: Note

    var body: some View {
        Button("Copy as Plain Text", systemImage: "doc.on.doc") {
            NoteEditorSession.saveOpenEdits(of: note.id)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(NoteExport.plainText(title: note.title, text: note.plainText), forType: .string)
        }
        Section("Share as File") {
            let file = NoteExportFile(note: note)
            ShareLink(item: file, preview: SharePreview(NoteExport.filename(forTitle: note.title))) {
                Label(file.kind.menuTitle, systemImage: "doc.richtext")
            }
            ShareLink(item: NoteExportFile(note: note, kind: .plainText),
                      preview: SharePreview(NoteExport.filename(forTitle: note.title))) {
                Label("Plain Text…", systemImage: "doc.plaintext")
            }
        }
        Divider()
        Button("Print…", systemImage: "printer") { NotePrinter.print(note) }
    }
}

// MARK: - Files made when shared

/// A note as a file, made only when a share destination asks for it, so drawing the menu costs
/// nothing. It carries the note's id (it must be `Sendable`) and finds the note again then.
struct NoteExportFile: Transferable {
    enum Kind: Sendable {
        case richText, richTextWithPictures, markdown, plainText

        var contentType: UTType {
            switch self {
            case .richText: .rtf
            case .richTextWithPictures: .rtfd
            case .markdown: UTType(filenameExtension: "md", conformingTo: .plainText) ?? .plainText
            case .plainText: .plainText
            }
        }

        var menuTitle: LocalizedStringKey {
            switch self {
            case .richText, .richTextWithPictures: "Rich Text…"
            case .markdown: "Markdown…"
            case .plainText: "Plain Text…"
            }
        }
    }

    let noteID: UUID
    let kind: Kind

    /// The note in its own format: RTF, RTFD when it holds pictures, or Markdown.
    init(note: Note) {
        noteID = note.id
        if note.type.isMarkdown {
            kind = .markdown
        } else {
            // Pictures taken out of the text go to the Trash, so live pictures are the ones shown.
            kind = note.liveAttachments.contains { $0.mimeType.hasPrefix("image/") } ? .richTextWithPictures : .richText
        }
    }

    init(note: Note, kind: Kind) {
        noteID = note.id
        self.kind = kind
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .rtf) { try await $0.makeFile() }
            .exportingCondition { $0.kind == .richText }
        FileRepresentation(exportedContentType: .rtfd) { try await $0.makeFile() }
            .exportingCondition { $0.kind == .richTextWithPictures }
        FileRepresentation(exportedContentType: Kind.markdown.contentType) { try await $0.makeFile() }
            .exportingCondition { $0.kind == .markdown }
        FileRepresentation(exportedContentType: .plainText) { try await $0.makeFile() }
            .exportingCondition { $0.kind == .plainText }
    }

    /// Writes the file into a new folder in the temporary directory, named after the note.
    @MainActor
    private func makeFile() throws -> SentTransferredFile {
        let id = noteID
        guard let context = NorthTraceApp.mainContext,
              let note = try context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })).first,
              note.isLive, !note.isInTrash else {
            throw CocoaError(.fileNoSuchFile)
        }
        NoteEditorSession.saveOpenEdits(of: id)
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = NoteExport.filename(forTitle: note.title)
        let ext = kind.contentType.preferredFilenameExtension ?? "txt"
        let url = folder.appending(path: "\(name).\(ext)")

        switch kind {
        case .plainText:
            try Data(NoteExport.plainText(title: note.title, text: note.plainText).utf8).write(to: url)
        case .markdown:
            try Data(NoteExport.markdown(title: note.title, text: note.content).utf8).write(to: url)
        case .richText, .richTextWithPictures:
            let document = NotePrinter.document(for: note)
            if kind == .richTextWithPictures {
                guard let wrapper = NoteDocument.rtfd(document) else { throw CocoaError(.fileWriteUnknown) }
                try wrapper.write(to: url, options: .atomic, originalContentsURL: nil)
            } else {
                guard let data = NoteDocument.rtf(document) else { throw CocoaError(.fileWriteUnknown) }
                try data.write(to: url)
            }
        }
        return SentTransferredFile(url)
    }
}

// MARK: - Printing

/// Prints a note through the system's Print dialog, which also saves it as a PDF.
enum NotePrinter {

    /// The note as a document: rich text formatted, Markdown as its text in the body style.
    static func document(for note: Note) -> NSAttributedString {
        if note.type.isMarkdown {
            return NSAttributedString(string: NoteExport.markdown(title: note.title, text: note.content),
                                      attributes: [.font: NSFont.preferredFont(forTextStyle: .body)])
        }
        let text = NoteBodyCodec.decode(note.content)
        let titleLine = NoteExport.needsTitleLine(title: note.title, text: note.plainText) ? note.title : nil
        return NoteDocument.attributed(text, titleLine: titleLine, pictures: note.pictureSource)
    }

    static func print(_ note: Note) {
        NoteEditorSession.saveOpenEdits(of: note.id)
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        info.horizontalPagination = .fit
        info.isVerticallyCentered = false
        let width = info.paperSize.width - info.leftMargin - info.rightMargin
        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 1))
        view.textStorage?.setAttributedString(document(for: note))
        view.isVerticallyResizable = true
        view.sizeToFit()
        // Paper is white whatever the screen's appearance: print in the light appearance.
        view.appearance = NSAppearance(named: .aqua)
        let operation = NSPrintOperation(view: view, printInfo: info)
        operation.jobTitle = NoteExport.filename(forTitle: note.title)
        operation.run()
    }
}

// MARK: - File ▸ Print (⌘P)

extension FocusedValues {
    /// The note on screen in the focused window, for File ▸ Print.
    @Entry var printableNote: Note?
    /// The open note's editor in the focused window, for the Format menu's note items.
    @Entry var noteEditor: NoteEditorController?
}

/// File ▸ Print… prints the note on screen (⌘P). Format ▸ Add Link… (⇧⌘K), Checklist (⇧⌘7)
/// and Add Comment… (⌥⌘M) act on the open note's editor. Their shortcuts live here, in the menu bar, because a
/// shortcut on a button inside a toolbar menu doesn't fire until that menu has been opened
/// (Phase 11: ⇧⌘K did nothing from the format bar's Link menu).
struct NoteCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .printItem) {
            PrintNoteButton()
        }
        CommandGroup(after: .textFormatting) {
            NoteFormatMenuItems()
        }
    }
}

private struct NoteFormatMenuItems: View {
    @FocusedValue(\.noteEditor) private var editor

    var body: some View {
        Divider()
        Button("Add Link…") { editor?.perform(.insertLink) }
            .keyboardShortcut("k", modifiers: [.command, .shift])
            .disabled(editor?.supports(.insertLink) != true)
        Button("Checklist") { editor?.perform(.setList(.checklist)) }
            .keyboardShortcut("7", modifiers: [.command, .shift])
            .disabled(editor?.supports(.setList(.checklist)) != true)
        Button("Add Comment…") { editor?.perform(.comment) }
            .keyboardShortcut("m", modifiers: [.command, .option])
            .disabled(editor?.supports(.comment) != true)
    }
}

private struct PrintNoteButton: View {
    @FocusedValue(\.printableNote) private var note

    var body: some View {
        Button("Print…") {
            if let note { NotePrinter.print(note) }
        }
        .keyboardShortcut("p")
        .disabled(note == nil)
    }
}
