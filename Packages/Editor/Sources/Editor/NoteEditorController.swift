//
//  NoteEditorController.swift
//  Editor
//
//  Phase 5, file 62 (split from Helix 1's RichTextEditorView): the toolbar's handle on the open
//  note editor. The screen owns one per open note and gives it to both the editor and the
//  toolbar. Replaces Helix's `formatActions` closures and `onFormattingChange` callback:
//  - The toolbar calls `perform(_:)` with a `NoteFormatCommand`; the editor that's showing
//    attaches itself, so a command always reaches the note on screen (Helix's closures were
//    captured by whichever editor filled them in).
//  - `formatting` is what the toolbar shows as active (`NoteFormattingState`).
//  - Commands that need the person first (a link, a note link, a comment) return `false`; the
//    screen asks, then calls `insertLink` or `addComment`.
//

import Foundation
import Observation

@MainActor @Observable
public final class NoteEditorController {

    /// What's active at the caret or across the selection, for the toolbar.
    public internal(set) var formatting = NoteFormattingState()

    /// The open editor's way of applying edits. Set by the editor while it's on screen.
    @ObservationIgnored private(set) var editor: (any NoteEditing)?
    /// Changes when another editor attaches, so the toolbar re-asks what it supports.
    private var attachedEditors = 0

    /// Called by an editor as it comes on screen (and on every update; only a different
    /// editor counts as a change, so re-attaching doesn't loop SwiftUI's updates).
    func attach(_ editor: any NoteEditing) {
        guard editor !== self.editor else { return }
        self.editor = editor
        attachedEditors += 1
    }

    public init() {}

    /// Applies a toolbar or menu command. Returns `false` when the command needs the person
    /// first (a link, a note link, a comment), or there's no editor on screen.
    @discardableResult
    public func perform(_ command: NoteFormatCommand) -> Bool {
        editor?.perform(command) ?? false
    }

    /// Whether the open editor can do `command` (a Markdown editor has no underline or
    /// highlights, for example). The toolbar greys out what it can't do, and never removes
    /// an item: toolbars are fixed per screen.
    public func supports(_ command: NoteFormatCommand) -> Bool {
        _ = attachedEditors
        return editor?.supports(command) ?? false
    }

    /// Links the selection (or `label`) to `url`: a web address or a note's link.
    public func insertLink(_ url: URL, label: String) {
        editor?.apply(named: String(localized: "Add Link", bundle: .module)) { text, selection in
            NoteLinks.insertLink(url, label: label, into: text, replacing: selection)
        }
    }

    /// Puts a comment on the selected words (blank text removes it).
    public func addComment(_ comment: String) {
        editor?.apply(named: String(localized: "Comment", bundle: .module)) { text, selection in
            NoteFormatter.addComment(comment, to: text, selection: selection)
        }
    }

    /// Takes a picture out of the text, as one undo step in the editor. The note's session then
    /// moves the picture to the Trash when it saves, and brings it back if Undo puts it back.
    /// Returns `false` when no editor is showing the picture.
    @discardableResult
    public func removePicture(_ id: UUID) -> Bool {
        guard let editor else { return false }
        var removed = false
        editor.apply(named: String(localized: "Remove Picture", bundle: .module)) { text, selection in
            let edit = NoteFormatter.removePicture(id, from: text, selection: selection)
            removed = edit != nil
            return edit
        }
        return removed
    }

    /// Puts a picture already stored on the note at the selection, on its own line.
    public func insertPicture(_ id: UUID) {
        editor?.apply(named: String(localized: "Add Picture", bundle: .module)) { text, selection in
            NoteFormatter.insertPicture(id, into: text, replacing: selection)
        }
    }
}

/// What an on-screen editor offers its controller.
@MainActor
protocol NoteEditing: AnyObject {
    func perform(_ command: NoteFormatCommand) -> Bool
    func supports(_ command: NoteFormatCommand) -> Bool
    /// Applies an edit built from the stored text and the selection, as one named undo step.
    func apply(named action: String, _ edit: (AttributedString, Range<AttributedString.Index>) -> NoteEdit?)
}
