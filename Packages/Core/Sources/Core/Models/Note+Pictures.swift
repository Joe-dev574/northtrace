//
//  Note+Pictures.swift
//  Core
//
//  Ported from Helix 1's NoteImageHandling.swift and NoteAttachmentImport.swift (Phase 5,
//  file 60): pictures and files on a note. Changes from Helix:
//  - A picture is made smaller before it's stored (`PictureCompression`); Helix stored every
//    photo at full size.
//  - One MIME rule, from the file's type (`UTType`). Helix had two helpers with different
//    fallbacks, and one called any unknown file "image/png".
//  - No save in the middle of an edit (Helix saved the context to get an id); the id exists
//    as soon as the row does.
//  - Removing a file is a soft delete (it can come back from the Trash), and the editor takes
//    a picture's anchor out of the text in the same undo step. Helix deleted the row for good
//    and left the picture's character in the text.
//  - A picture pasted from another note is copied onto this note (`adoptPictures`), so the
//    note doesn't depend on the other one staying alive.
//  - The picture's text anchor and the editor-side work stay in Editor (NotePictureSource).
//

import Foundation
import SwiftData
import UniformTypeIdentifiers

extension NoteAttachment {

    /// The MIME type for a file name ("application/octet-stream" when the type is unknown).
    public nonisolated static func mimeType(forFilename filename: String) -> String {
        UTType(filenameExtension: (filename as NSString).pathExtension)?.preferredMIMEType ?? "application/octet-stream"
    }
}

extension Note {

    /// Stores a pasted, dropped or chosen picture on the note, made smaller first.
    @discardableResult
    public func addPicture(_ data: Data, type: UTType, filename: String? = nil) -> NoteAttachment {
        let prepared = PictureCompression.prepared(data, type: type)
        let fileExtension = prepared.type.preferredFilenameExtension ?? "png"
        let name = filename.map { (($0 as NSString).deletingPathExtension as NSString).appendingPathExtension(fileExtension) ?? $0 }
            ?? String(localized: "Picture", bundle: .module) + "." + fileExtension
        let picture = NoteAttachment(filename: name, mimeType: prepared.type.preferredMIMEType ?? "image/png", data: prepared.data)
        modelContext?.insert(picture)
        attach(picture)
        return picture
    }

    /// Stores any file (a PDF, a document) on the note as it is.
    @discardableResult
    public func addFile(_ data: Data, filename: String) -> NoteAttachment {
        let file = NoteAttachment(filename: filename, mimeType: NoteAttachment.mimeType(forFilename: filename), data: data)
        modelContext?.insert(file)
        attach(file)
        return file
    }

    /// Moves a file to the Trash. The caller takes a picture's anchor out of the note's text in
    /// the same undo step (`NoteBodyCodec.removingPicture` in Editor).
    public func removeAttachment(_ attachment: NoteAttachment, at date: Date = .now) {
        guard attachment.note === self, !attachment.isInTrash else { return }
        attachment.moveToTrash(at: date)
        touch(at: date)
    }

    /// Copies onto this note the pictures among `ids` that belong to other notes (pasted from
    /// another note), and returns the old id → new id for each copy, so the editor can point
    /// the text at the copies. Pictures already on this note, or not found, are left alone.
    @MainActor
    public func adoptPictures(_ ids: [UUID], in context: ModelContext) -> [UUID: UUID] {
        let own = Set((attachments ?? []).map(\.id))
        var copies: [UUID: UUID] = [:]
        for id in Set(ids) where !own.contains(id) {
            var descriptor = FetchDescriptor<NoteAttachment>(predicate: #Predicate { $0.id == id })
            descriptor.fetchLimit = 1
            guard let original = (try? context.fetch(descriptor))?.first else { continue }
            let copy = NoteAttachment(filename: original.filename, mimeType: original.mimeType, data: original.data)
            context.insert(copy)
            attach(copy)
            copies[id] = copy.id
        }
        return copies
    }

    /// Live pictures and files, in the order they were added.
    public var liveAttachments: [NoteAttachment] {
        (attachments ?? []).filter { !$0.isInTrash }.sorted { $0.createdAt < $1.createdAt }
    }
}
