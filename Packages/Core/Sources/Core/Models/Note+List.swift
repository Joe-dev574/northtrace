//
//  Note+List.swift
//  Core
//
//  The rules behind the note list (Phase 5, file 68), taken out of Helix 1's NoteListView,
//  NoteRowView and NoteCardView so they're tested without a screen. Changes from Helix:
//  - The filter searches the title, the words (`plainText`) and the project. Helix searched
//    `content`, the stored RTF of rich-text notes, so a filter like "par" or "fonttbl" matched
//    every one of them.
//  - Sort orders have stable names (`NoteSortOrder`) and the choice is kept; Helix's raw values
//    were the English menu text and its order reset at every launch. Pinned notes come first in
//    every order, as in Apple Notes (Helix's list ignored pins).
//  - A new note has no title (it follows the first line) and goes to the top of a manually
//    ordered list; Helix titled it "Untitled" and put it at the bottom.
//  - Duplicate copies the pictures and files too, and returns which copy replaced which
//    picture so the editor's text can point at the copies. Helix copied the text only, so the
//    copy's pictures were still the original's, and it set the tags on one side.
//  - The preview comes from the stored words, never by decoding the body.
//

import Foundation
import SwiftData

/// How a note list is ordered. Stored (in the window's settings); never rename the raw values.
public nonisolated enum NoteSortOrder: String, CaseIterable, Identifiable, Sendable {
    case updated
    case created
    case title
    /// The order people drag notes into (`Note.sortIndex`).
    case manual

    public static let defaultOrder = NoteSortOrder.updated

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .updated: String(localized: "Date Edited", bundle: .module)
        case .created: String(localized: "Date Created", bundle: .module)
        case .title: String(localized: "Title", bundle: .module)
        case .manual: String(localized: "Manually", bundle: .module)
        }
    }
}

public nonisolated enum NoteListing {

    /// `notes` in `order`, pinned notes first. Ties fall back to the id, so the order is the
    /// same on every redraw and every device.
    public static func sorted(_ notes: [Note], by order: NoteSortOrder) -> [Note] {
        notes.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            switch order {
            case .updated where lhs.updatedAt != rhs.updatedAt: return lhs.updatedAt > rhs.updatedAt
            case .created where lhs.createdAt != rhs.createdAt: return lhs.createdAt > rhs.createdAt
            case .manual where lhs.sortIndex != rhs.sortIndex: return lhs.sortIndex < rhs.sortIndex
            case .title:
                let order = lhs.title.localizedStandardCompare(rhs.title)
                if order != .orderedSame { return order == .orderedAscending }
            default: break
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    /// The notes whose title, words, project or tags contain every word of `query` (any case,
    /// any accents). A blank query keeps them all.
    public static func matching(_ notes: [Note], query: String) -> [Note] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return notes }
        return notes.filter { note in
            let haystack = ([note.title, note.plainText, note.project?.title ?? ""]
                            + note.liveTags.map(\.name)).joined(separator: "\n")
            return words.allSatisfy { haystack.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }

    /// A line of the note's words for its row: the text after the title line, with Markdown's
    /// line markers (headings, list and checklist marks, quotes) left out and lines joined.
    public static func preview(of note: Note, limit: Int = 160) -> String {
        var lines = note.plainText.split(whereSeparator: \.isNewline)
            .map { stripMarkers(String($0)) }
            .filter { !$0.isEmpty }
        if let first = lines.first, first == note.title.trimmingCharacters(in: .whitespaces) {
            lines.removeFirst()
        }
        let joined = lines.joined(separator: " ")
        return joined.count > limit ? String(joined.prefix(limit)) + "…" : joined
    }

    private static func stripMarkers(_ line: String) -> String {
        var text = line.trimmingCharacters(in: .whitespaces)
        for marker in ["- [ ] ", "- [x] ", "- [X] ", "* [ ] ", "* [x] ", "- ", "* ", "+ ", "> "] where text.hasPrefix(marker) {
            text.removeFirst(marker.count)
            break
        }
        if text.hasPrefix("#") {
            text = String(text.drop { $0 == "#" }).trimmingCharacters(in: .whitespaces)
        }
        return text
    }

    /// Puts `notes` (shown in manual order) into the order a drag made, numbering them from
    /// the top. Only notes whose place changed are touched, so a drag doesn't re-sync the list.
    public static func move(_ notes: [Note], fromOffsets source: IndexSet, toOffset destination: Int) {
        var reordered = notes
        reordered.move(fromOffsets: source, toOffset: destination)
        for (index, note) in reordered.enumerated() where note.sortIndex != index {
            note.sortIndex = index
            note.touch()
        }
    }
}

extension Note {

    /// A new, empty note of `type`, filed in `folder` and in `project` (or the folder's
    /// project), placed at the top of a manually ordered list. Its title follows its first line.
    @MainActor
    public static func makeNew(type: NoteType = .defaultType, in folder: Folder? = nil, project: Project? = nil,
                               context: ModelContext) -> Note {
        let note = Note(title: "", type: type)
        let lowest = (try? context.fetch(FetchDescriptor<Note>(sortBy: [SortDescriptor(\.sortIndex)])).first?.sortIndex) ?? 0
        note.sortIndex = lowest - 1
        context.insert(note)
        note.file(in: folder)
        note.assign(to: project ?? folder?.project)
        return note
    }

    /// A copy of the note: its text, folder, project, tags, pin and a copy of every live picture
    /// and file. Returns the copy and which new picture replaced which old one (the caller
    /// points a rich-text body's anchors at the copies).
    @MainActor
    public func duplicate(by device: DeviceIdentity, at date: Date = .now) -> (copy: Note, pictures: [UUID: UUID]) {
        let copy = Note(title: String(localized: "\(title) copy", bundle: .module,
                                      comment: "Title of a duplicated note. The argument is the original title."),
                        type: type)
        modelContext?.insert(copy)
        copy.edit(content: content, plainText: plainText, by: device, at: date)
        copy.file(in: folder)
        copy.assign(to: project)
        for tag in tags ?? [] where !tag.isInTrash { copy.addTag(tag) }
        copy.isPinned = isPinned
        copy.sortIndex = sortIndex
        var pictures: [UUID: UUID] = [:]
        for attachment in liveAttachments {
            let copied = NoteAttachment(filename: attachment.filename, mimeType: attachment.mimeType, data: attachment.data)
            modelContext?.insert(copied)
            copy.attach(copied)
            pictures[attachment.id] = copied.id
        }
        return (copy, pictures)
    }

    /// Pins or unpins the note.
    public func setPinned(_ pinned: Bool) {
        guard pinned != isPinned else { return }
        isPinned = pinned
        touch()
    }
}
