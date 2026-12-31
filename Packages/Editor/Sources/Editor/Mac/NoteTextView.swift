//
//  NoteTextView.swift
//  Editor
//
//  Ported from Helix 1's RichTextEditorView.swift (Phase 5, file 62, split; began as the
//  spike 0.5 view): the Mac's TextKit 2 editor for a rich-text note's body. It edits the
//  semantic `AttributedString` the note stores (NoteBodyCodec), so what's on screen is always
//  what's saved. The coordinator (NoteTextView+Coordinator) does the work. Changes from Helix:
//  - One input for the note's text (the stored body) instead of an RTF string plus image
//    resolvers, a cross-note resolver and a set of the note's picture ids. Pictures come
//    through `NotePictureSource`; a picture copied from another note arrives as a picture and is
//    stored on this one, so the system clipboard is never rewritten (Helix replaced whatever was
//    on it, for every app).
//  - The toolbar talks to the editor through a `NoteEditorController`, not a struct of closures.
//  - No iPhone editor: the phone only reads notes (`NoteBodyView`).
//  - Content loads straight away; Helix deferred every load a run-loop turn to dodge a TextKit 1
//    layout warning, which let a quick note switch show the old text.
//  - The editor never touches TextKit 1 (`layoutManager`), which would switch it to TextKit 1
//    for good.
//
//  Helix lesson: an editor must re-bind when the note changes. The coordinator takes the newest
//  binding on every update and reloads when `noteID` changes.
//

#if os(macOS)
import AppKit
import SwiftUI

public struct NoteTextView: NSViewRepresentable {
    @Binding var text: AttributedString
    let noteID: UUID
    let pictures: NotePictureSource
    let controller: NoteEditorController?
    let openLink: (URL) -> Bool
    let suggestNotes: (String) -> [NoteLinkSuggestion]

    /// - Parameters:
    ///   - text: the note's body (decode it with `NoteBodyCodec`).
    ///   - noteID: the note being edited. A new id reloads the view and starts a fresh undo history.
    ///   - pictures: reads and stores the note's pictures.
    ///   - controller: the toolbar's handle on this editor.
    ///   - openLink: opens a NorthTrace link (`northtrace://…`); return `false` to let the
    ///     system open it. Web links always open in the browser.
    ///   - suggestNotes: the notes to offer after `[[query` (SyncResolver.suggestions in Core).
    public init(text: Binding<AttributedString>, noteID: UUID, pictures: NotePictureSource,
                controller: NoteEditorController? = nil, openLink: @escaping (URL) -> Bool = { _ in false },
                suggestNotes: @escaping (String) -> [NoteLinkSuggestion] = { _ in [] }) {
        _text = text
        self.noteID = noteID
        self.pictures = pictures
        self.controller = controller
        self.openLink = openLink
        self.suggestNotes = suggestNotes
    }

    public func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    public func makeNSView(context: Context) -> NSScrollView {
        let textView = NoteEditorTextView(usingTextLayoutManager: true)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false
        scrollView.documentView = textView
        Self.configure(textView, coordinator: context.coordinator)
        context.coordinator.load(text, noteID: noteID, into: textView)
        return scrollView
    }

    public func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView else { return }
        // A trashed note is read-only; its text can still be selected and copied.
        textView.isEditable = context.environment.isEnabled
        coordinator.attach(to: textView)
        // Reload only for another note or a change made elsewhere (not our own edit echoed back).
        if noteID != coordinator.loadedNoteID || text != coordinator.lastText {
            coordinator.load(text, noteID: noteID, into: textView)
        }
    }

    /// Sets up a text view as a note editor (shared with the tests, so they check the real setup).
    static func configure(_ textView: NSTextView, coordinator: Coordinator) {
        textView.isRichText = true
        textView.importsGraphics = true
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isAutomaticLinkDetectionEnabled = true
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 16, height: 16)
        textView.delegate = coordinator
        // The storage reports every change to the characters, Undo and Redo included.
        textView.textStorage?.delegate = coordinator
        coordinator.attach(to: textView)
    }

    /// The editor is going away: a batched edit (a very large note) is written first.
    public static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) {
        coordinator.flushPendingReadBack()
    }
}
#endif
