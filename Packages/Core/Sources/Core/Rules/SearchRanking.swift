//
//  SearchRanking.swift
//  Core
//
//  The Search screen's rule (Phase 7, file 86), taken out of Helix 1's SearchView.swift so
//  it's tested: which tasks and notes match, and in what order. Changes from Helix:
//  - Matching is the lists' own (`TaskListing.matching`, `NoteListing.matching`): every word
//    of the query, in any order, ignoring case and accents, in the title, the words, the
//    project and the tags. Helix matched the whole phrase, case only, so "milk buy" missed
//    "buy milk" and "cafe" missed "café", and it searched a note's stored rich text
//    (`content`), not its words, so formatting codes could match.
//  - Title matches come first, then the most recently changed, then by id, so the order is the
//    same on every redraw. Helix had no last tie-break.
//

import Foundation

public nonisolated enum SearchRanking {

    /// The tasks matching `query`, best first. A blank query finds nothing.
    public static func tasks(_ tasks: [UserTask], query: String) -> [UserTask] {
        let words = words(in: query)
        guard !words.isEmpty else { return [] }
        let live = tasks.filter { !$0.isInTrash }
        return ranked(TaskListing.matching(live, query: query), words: words, title: \.title)
    }

    /// The notes matching `query`, best first. A blank query finds nothing.
    public static func notes(_ notes: [Note], query: String) -> [Note] {
        let words = words(in: query)
        guard !words.isEmpty else { return [] }
        let live = notes.filter { !$0.isInTrash }
        return ranked(NoteListing.matching(live, query: query), words: words, title: \.title)
    }

    static func words(in query: String) -> [String] {
        query.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// Title matches first (every word in the title), then newest change, then id.
    static func ranked<Item: SyncedRecord>(_ items: [Item], words: [String],
                                                  title: KeyPath<Item, String>) -> [Item] {
        func inTitle(_ item: Item) -> Bool {
            words.allSatisfy { item[keyPath: title].range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
        return items
            .map { (item: $0, inTitle: inTitle($0)) }
            .sorted { lhs, rhs in
                if lhs.inTitle != rhs.inTitle { return lhs.inTitle }
                if lhs.item.updatedAt != rhs.item.updatedAt { return lhs.item.updatedAt > rhs.item.updatedAt }
                return lhs.item.id.uuidString < rhs.item.id.uuidString
            }
            .map(\.item)
    }
}
