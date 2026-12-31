//
//  SyncResolver+Links.swift
//  Core
//
//  Ported from Helix 1's NoteLinkHandling.swift and RichTextCodec.suggestWikilinkTitles
//  (Phase 5, file 59): suggestions while someone types `[[`, and backlinks. Changes from Helix:
//  - Suggestions are notes, not titles, so choosing one links its id; two notes with the same
//    title both appear. Helix deduplicated titles, so the second note couldn't be linked.
//  - Backlinks are the notes whose stored body contains this note's link
//    (`northtrace://note/<id>`), found by a query in the store. Helix decoded every note's RTF
//    and searched for `[[Title]]`, which broke on a rename and was case-sensitive while its
//    snippet search wasn't.
//

import Foundation
import SwiftData

nonisolated extension SyncResolver {

    /// The notes to offer after `[[query`: live notes with a title, not `excluding` (the note
    /// being edited), titles starting with the query first, then titles containing it, each
    /// alphabetical; at most `limit`. An empty query offers the first titles alphabetically.
    public static func suggestions(for query: String, in notes: [Note], excluding: UUID? = nil, limit: Int = 8) -> [Note] {
        let wanted = comparableTitle(query)
        let candidates = notes.filter { note in
            !note.isInTrash && note.id != excluding && !comparableTitle(note.title).isEmpty
        }
        let alphabetical: (Note, Note) -> Bool = { lhs, rhs in
            let order = lhs.title.localizedStandardCompare(rhs.title)
            return order != .orderedSame ? order == .orderedAscending : lhs.id.uuidString < rhs.id.uuidString
        }
        guard !wanted.isEmpty else { return Array(candidates.sorted(by: alphabetical).prefix(limit)) }
        let starting = candidates.filter { comparableTitle($0.title).hasPrefix(wanted) }.sorted(by: alphabetical)
        let containing = candidates.filter {
            let title = comparableTitle($0.title)
            return !title.hasPrefix(wanted) && title.contains(wanted)
        }.sorted(by: alphabetical)
        return Array((starting + containing).prefix(limit))
    }
}

extension Note {

    /// Live notes that link to this one, newest edit first.
    @MainActor
    public func backlinks(in context: ModelContext) -> [Note] {
        guard let link = SyncResolver.link(toNote: id)?.absoluteString else { return [] }
        let ownID = id
        let descriptor = FetchDescriptor<Note>(
            predicate: #Predicate { $0.deletedAt == nil && $0.id != ownID && $0.content.contains(link) },
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }
}
