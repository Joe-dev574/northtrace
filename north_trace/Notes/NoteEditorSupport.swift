//
//  NoteEditorSupport.swift
//  north_trace
//
//  Phase 5, file 67 (split from Helix 1's NoteEditorView.swift and its companion files): what
//  the app hands the Editor package for one note. Editor never depends on Core, so the app
//  supplies the note's pictures, the notes to offer after `[[`, and what a link opens.
//  Changes from Helix:
//  - Links to notes open through the router; Helix posted a notification with the note's id
//    in `userInfo`.
//  - Suggestions come from `SyncResolver.suggestions` and link by id; Helix suggested titles.
//  - One importer for both Attach choices. Helix had a second `.fileImporter` for pictures,
//    which SwiftUI silently dropped, so "Attach File" did nothing until it moved pictures to a
//    Photos picker.
//

import Core
import Editor
import SwiftData
import UniformTypeIdentifiers

extension Note {

    /// The note's pictures for the editor: their bytes, and a place to store pasted ones.
    var pictureSource: NotePictureSource {
        NotePictureSource(
            data: { [weak self] id in (self?.attachments ?? []).first { $0.id == id }?.data },
            add: { [weak self] data, type in self?.addPicture(data, type: type).id })
    }

    /// Notes to offer after `[[`, as links by id.
    func linkSuggestions(for query: String, in context: ModelContext) -> [NoteLinkSuggestion] {
        Note.linkSuggestions(for: query, in: context, excluding: id)
    }

    /// Notes to offer after `[[` anywhere Markdown is typed (a note, or a Dev record's notes,
    /// file 88), leaving out the note being edited.
    static func linkSuggestions(for query: String, in context: ModelContext, excluding excluded: UUID? = nil) -> [NoteLinkSuggestion] {
        let notes = (try? context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.deletedAt == nil }))) ?? []
        return SyncResolver.suggestions(for: query, in: notes, excluding: excluded).compactMap { note in
            SyncResolver.link(toNote: note.id).map {
                NoteLinkSuggestion(id: note.id, title: note.title,
                                   detail: note.folder?.name ?? note.project?.title ?? "", url: $0)
            }
        }
    }

    /// Stores a file chosen in Attach: a picture goes into the text at the caret (`insert`),
    /// any other file onto the note. Returns `false` when the file couldn't be read.
    @discardableResult
    func importFile(at url: URL, as choice: NoteAttachChoice, insert: (UUID) -> Void) -> Bool {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return false }
        if choice == .picture, let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image) {
            insert(addPicture(data, type: type, filename: url.lastPathComponent).id)
        } else {
            addFile(data, filename: url.lastPathComponent)
        }
        return true
    }
}

extension Note {

    /// `duplicate(by:)` (Core), with a rich-text copy's picture anchors pointed at the copied
    /// pictures. Core can't read a rich-text body, so the app does this half.
    func duplicateWithPictures(by device: DeviceIdentity) -> Note {
        let (copy, pictures) = duplicate(by: device)
        if !copy.type.isMarkdown, !pictures.isEmpty {
            let text = NoteBodyCodec.replacingPictureIDs(pictures, in: NoteBodyCodec.decode(copy.content))
            let stored = NoteBodyCodec.stored(text)
            copy.edit(content: stored.content, plainText: stored.plainText, by: device)
        }
        return copy
    }
}

extension DeviceIdentity {
    /// This Mac, for the edit stamps sync compares.
    static let thisMac = DeviceIdentity.load(name: Host.current().localizedName ?? "Mac")
}

extension AppRouter {

    /// Opens a link clicked in a note. Returns `true` for a link to another note (opened
    /// here); `false` lets the editor open web links in the browser.
    func openNoteLink(_ url: URL) -> Bool {
        guard let id = SyncResolver.noteID(from: url) else { return false }
        open(.note(id))
        return true
    }
}
