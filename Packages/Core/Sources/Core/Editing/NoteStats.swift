//
//  NoteStats.swift
//  Core
//
//  From Helix 1's NoteEditorView.swift status bar (Phase 5, file 67): how long a note is.
//  Helix worked it out in the view and wrote "\(n) words" with no plural forms; here it's a
//  tested fact and the screen words it through the String Catalog.
//

import Foundation

/// A note's length: words, characters, and roughly how long it takes to read.
public nonisolated struct NoteStats: Equatable, Sendable {
    public let words: Int
    public let characters: Int
    /// Whole minutes at 200 words a minute, at least 1 for a note with any words.
    public let readingMinutes: Int

    /// Reading speed used for `readingMinutes`.
    public static let wordsPerMinute = 200

    public init(plainText: String) {
        // The system's word boundaries, so "don't" is one word and languages without spaces
        // between words count too (Helix split on spaces).
        var count = 0
        plainText.enumerateSubstrings(in: plainText.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in
            count += 1
        }
        words = count
        characters = plainText.count
        readingMinutes = count == 0 ? 0 : max(1, Int((Double(count) / Double(Self.wordsPerMinute)).rounded(.up)))
    }
}
