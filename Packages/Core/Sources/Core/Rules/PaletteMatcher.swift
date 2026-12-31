//
//  PaletteMatcher.swift
//  Core
//
//  Ported from Helix 1's Services/CommandPaletteMatcher.swift (Phase 7, file 87): how well a
//  row's text matches what's typed in the command palette. Score tiers, higher is better:
//    - the text starts with the query ........................ 10,000
//    - a word in the text starts with it (after a space or . - _ / :) 7,500
//    - the text contains it ...................................  5,000
//    - its letters appear in order ("tdy" in "Today") .........  2,500
//  minus the text's length (up to 250), so shorter titles win ties: "to" ranks "Today" above
//  "Yesterday's Wins Log". Changes from Helix: case and accents are both ignored ("cafe"
//  finds "Café"); Helix compared lowercased text only.
//

import Foundation

public nonisolated enum PaletteMatcher {

    /// How well `text` matches `query`, or `nil` when it doesn't. A blank query matches every
    /// row with 0, so the palette shows its rows in their own order.
    public static func score(_ text: String, query: String) -> Int? {
        let wanted = fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !wanted.isEmpty else { return 0 }
        let candidate = fold(text)
        guard !candidate.isEmpty else { return nil }
        let penalty = min(candidate.count, 250)

        if candidate.hasPrefix(wanted) { return 10_000 - penalty }
        if startsAWord(wanted, in: candidate) { return 7_500 - penalty }
        if candidate.contains(wanted) { return 5_000 - penalty }
        if hasLettersInOrder(wanted, in: candidate) { return 2_500 - penalty }
        return nil
    }

    /// The form compared: case and accents folded away.
    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// `true` when `query` begins right after a word boundary in `text`.
    private static func startsAWord(_ query: String, in text: String) -> Bool {
        let boundaries: Set<Character> = [" ", "-", "_", "/", ".", ":", "\t", "\n"]
        var afterBoundary = true
        var index = text.startIndex
        while index < text.endIndex {
            if afterBoundary, text[index...].hasPrefix(query) { return true }
            afterBoundary = boundaries.contains(text[index])
            index = text.index(after: index)
        }
        return false
    }

    /// `true` when every character of `query` appears in `text` in order.
    private static func hasLettersInOrder(_ query: String, in text: String) -> Bool {
        var wanted = query.startIndex
        for character in text where wanted < query.endIndex && character == query[wanted] {
            wanted = query.index(after: wanted)
        }
        return wanted == query.endIndex
    }
}
