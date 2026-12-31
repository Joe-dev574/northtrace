//
//  NotePictureSource.swift
//  Editor
//
//  Spike 0.5: how an editor or renderer reaches a note's pictures. The text holds only a
//  picture's id; the bytes live in the note's `NoteAttachment` rows, which the app owns. The
//  app hands the editor these two closures, so Editor never depends on Core or the store.
//

import Foundation
import UniformTypeIdentifiers

public struct NotePictureSource {
    /// The picture's bytes, or `nil` while it hasn't arrived from iCloud yet.
    public var data: (UUID) -> Data?
    /// Stores a pasted or dropped picture on the note and returns its new id, or `nil` if it
    /// couldn't be kept (the picture is then left out of the text).
    public var add: (Data, UTType) -> UUID?

    public init(data: @escaping (UUID) -> Data?, add: @escaping (Data, UTType) -> UUID?) {
        self.data = data
        self.add = add
    }

    /// No pictures: for previews and read-only text without a note.
    public static let none = NotePictureSource(data: { _ in nil }, add: { _, _ in nil })
}
