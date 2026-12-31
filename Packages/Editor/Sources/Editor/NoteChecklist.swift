//
//  NoteChecklist.swift
//  Editor
//
//  Ported from Helix 1's NoteChecklistActions.swift and RichTextCodec.nextChecklistLine
//  (Phase 5, file 58): a note's checklist items, and ticking one. Changes from Helix:
//  - In a rich-text note an item is a list item carrying the `checklist` attribute, and
//    ticking flips that attribute (decision 4954DC32). Helix found "- [ ]" in the line's text
//    and swapped the character inside the brackets, decoding and re-encoding the whole RTF.
//  - Markdown notes keep Markdown's own "- [ ]" / "- [x]" syntax: that's what Markdown is, and
//    `MarkdownChecklist` reads and ticks it.
//  - Pure, for both platforms; the inspector's list and the editor's checkboxes use it.
//

import Foundation

/// One checklist item in a note.
public nonisolated struct NoteChecklistItem: Identifiable, Equatable, Sendable {
    /// The item's line, counting from 0. It identifies the item within one version of the text.
    public let line: Int
    public let isTicked: Bool
    /// The item's words.
    public let text: String
    public var id: Int { line }
}

/// Checklist items in a rich-text (Compose) note.
public nonisolated enum NoteChecklist {

    /// Every checklist item, in order.
    public static func items(in text: AttributedString) -> [NoteChecklistItem] {
        let all = 0..<text.characters.count
        return NoteFormatter.lineOffsets(touching: all, in: text).enumerated().compactMap { number, line in
            let range = NoteFormatter.indices(of: line, in: text)
            guard let ticked = text[range].runs.first?.checklist else { return nil }
            let words = NoteBodyCodec.plainText(AttributedString(text[range])).trimmingCharacters(in: .whitespacesAndNewlines)
            return NoteChecklistItem(line: number, isTicked: ticked, text: words)
        }
    }

    /// The text with the item on `line` ticked or unticked; `nil` when that line isn't a
    /// checklist item.
    public static func toggling(line: Int, in text: AttributedString) -> AttributedString? {
        let all = 0..<text.characters.count
        let lines = NoteFormatter.lineOffsets(touching: all, in: text)
        guard lines.indices.contains(line) else { return nil }
        var result = text
        let range = NoteFormatter.indices(of: lines[line], in: result)
        guard let ticked = result[range].runs.first?.checklist else { return nil }
        result[range].checklist = !ticked
        return result
    }
}

/// Checklist items in a Markdown note: Markdown's own "- [ ] " and "- [x] ".
public nonisolated enum MarkdownChecklist {

    /// Every checklist item, in order. Leading spaces (a nested item) are allowed.
    public static func items(in markdown: String) -> [NoteChecklistItem] {
        lines(of: markdown).enumerated().compactMap { number, line in
            guard let marker = marker(in: line) else { return nil }
            let words = line[marker.upperBound...].trimmingCharacters(in: .whitespaces)
            return NoteChecklistItem(line: number, isTicked: marker.isTicked, text: words)
        }
    }

    /// The Markdown with the item on `line` ticked or unticked; `nil` when that line isn't an item.
    public static func toggling(line: Int, in markdown: String) -> String? {
        var all = lines(of: markdown)
        guard all.indices.contains(line), let marker = marker(in: all[line]) else { return nil }
        let replacement = marker.isTicked ? "- [ ] " : "- [x] "
        all[line].replaceSubrange(marker.range, with: replacement)
        return all.joined(separator: "\n")
    }

    /// What Return adds after a checklist line in a Markdown editor: a new unticked item, or,
    /// after an empty item, nothing but a line break so the list ends.
    public static func continuation(after line: String) -> String? {
        guard let marker = marker(in: line) else { return nil }
        let rest = line[marker.upperBound...].trimmingCharacters(in: .whitespaces)
        let indent = String(line[..<marker.range.lowerBound])
        return rest.isEmpty ? "\n" : "\n" + indent + "- [ ] "
    }

    private static func lines(of markdown: String) -> [String] {
        markdown.components(separatedBy: "\n")
    }

    private static func marker(in line: String) -> (range: Range<String.Index>, upperBound: String.Index, isTicked: Bool)? {
        guard let match = line.prefixMatch(of: #/(?<indent>\s*)- \[(?<state>[ xX])\] /#) else { return nil }
        let range = match.output.indent.endIndex..<match.range.upperBound
        return (range, match.range.upperBound, match.output.state != " ")
    }
}
