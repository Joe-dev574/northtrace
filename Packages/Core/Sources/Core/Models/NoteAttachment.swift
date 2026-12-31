//
//  NoteAttachment.swift
//  Core
//
//  Ported from Helix 1's Attachment.swift (Phase 2, file 12). Changes from Helix:
//  - Renamed: a model called `Attachment` clashes with Swift Testing's `Attachment`.
//    "NoteAttachment" rather than "Picture" because it also holds PDFs.
//  - The shared SyncedRecord fields.
//  - `note` arrived with Note (file 14); set through `Note.attach(_:)`.
//
//  Size: the bytes use external storage, which CloudKit syncs as an asset rather than
//  inside the record. Compressing large pictures before saving belongs to the Phase 5
//  picture pipeline.
//

import Foundation
import SwiftData

/// A file attached to a note: a picture or a PDF.
@Model
public nonisolated final class NoteAttachment: SyncedRecord {
    public var id: UUID = UUID()
    /// Original file name as supplied by the person or the file system.
    public var filename: String = ""
    /// MIME type, for example `image/png` or `application/pdf`.
    public var mimeType: String = ""
    /// The file's bytes, stored outside the row so list queries stay light.
    @Attribute(.externalStorage) public var data: Data = Data()
    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now
    public var deletedAt: Date?

    /// The note this file belongs to.
    public internal(set) var note: Note?
    /// The capture this photo came with, until the capture is sorted (Capture+Sorting).
    public internal(set) var capture: Capture?

    public init(filename: String, mimeType: String, data: Data) {
        self.filename = filename
        self.mimeType = mimeType
        self.data = data
    }

    /// `true` for any image type.
    public var isImage: Bool { mimeType.lowercased().hasPrefix("image/") }
    /// `true` for a PDF.
    public var isPDF: Bool { mimeType.lowercased() == "application/pdf" }
}
