//
//  TextSearch.swift
//  Core
//
//  The one matching rule for search and filter boxes (Phase 11, journal #527): every word of
//  the query, in any order, ignoring case and accents, somewhere in the item's fields. A blank
//  query matches everything. The Dev models' `matches(query:)` used to look for the whole
//  phrase and didn't ignore accents, so the Tech Debt filter missed "crash ipad" in "Crash on
//  launch … iPad", and Dev Home's search missed "cafe" in "Café".
//

import Foundation

public nonisolated enum TextSearch {

    /// `true` when every word of `query` is in one of `fields` (a blank query matches).
    public static func matches(_ query: String, in fields: [String]) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let text = fields.joined(separator: "\n")
        return words.allSatisfy { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}
