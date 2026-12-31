//
//  NoteBodyLayout.swift
//  Editor
//
//  Spike 0.5: how a stored note body is laid out for reading (the iPhone and iPad renderer).
//  The body is split into paragraphs, each with its block style, and a picture becomes a block
//  of its own. Pure, so it's tested without a view.
//

import Foundation

/// One block of a note being read: a paragraph of text or a picture.
public nonisolated struct NoteBlock: Identifiable, Equatable, Sendable {
    public enum Content: Equatable, Sendable {
        /// A paragraph without its line break. Empty for a blank line.
        case text(AttributedString, NoteBlockStyle)
        /// The picture with this `NoteAttachment` id.
        case picture(UUID)
    }

    /// The block's position in the note (blocks are read-only, so positions are stable).
    public let id: Int
    public let content: Content
}

public nonisolated enum NoteBodyLayout {

    public static func blocks(from text: AttributedString) -> [NoteBlock] {
        var contents: [NoteBlock.Content] = []
        var start = text.startIndex
        var index = start
        while index < text.endIndex {
            let next = text.characters.index(after: index)
            if text.characters[index] == "\n" {
                contents += paragraph(text[start..<index])
                start = next
            }
            index = next
        }
        // The last paragraph, unless the text ended with a line break.
        if start < text.endIndex { contents += paragraph(text[start..<text.endIndex]) }
        return contents.enumerated().map { NoteBlock(id: $0.offset, content: $0.element) }
    }

    /// A paragraph's blocks: its text, split around any pictures in it.
    private static func paragraph(_ slice: AttributedSubstring) -> [NoteBlock.Content] {
        let style = NoteBlockStyle(slice.runs.first { $0.picture == nil }?.presentationIntent)
        var contents: [NoteBlock.Content] = []
        var pending = AttributedString()
        var sawPicture = false
        for run in slice.runs {
            if let id = run.picture {
                if !pending.characters.isEmpty { contents.append(.text(pending, style)) }
                pending = AttributedString()
                contents.append(.picture(id))
                sawPicture = true
            } else {
                pending += AttributedString(slice[run.range])
            }
        }
        // Keep blank lines (they space the note out), but not the empty tail after a picture.
        if !pending.characters.isEmpty || !sawPicture { contents.append(.text(pending, style)) }
        return contents
    }
}
