//
//  NoteFormatter+Paragraphs.swift
//  Editor
//
//  Ported from Helix 1's NoteEditorFormatting.swift (Phase 5, file 57): paragraph styles and
//  lists. Changes from Helix:
//  - Both act on whole lines: every line the selection touches. Helix set a heading's font on
//    the selected characters only, so one word in a line could become a "heading".
//  - A paragraph style is a presentation intent, drawn from the system text styles; Helix set
//    fixed sizes (36, 28, 24, 20, 18, 16, 12 and 13 pt), which ignored the person's text size.
//  - Lists are list structure and a checklist tick is an attribute (decision 4954DC32), never
//    the typed prefixes Helix inserted, stripped and re-matched line by line. A paragraph
//    style and a list are one choice per line, as in Apple Notes' style menu: choosing Body
//    takes a line out of its list.
//  - A code block is the Monospaced style, never ``` fences typed into rich text.
//  - `listsFromTypedPrefixes` turns Helix's prefixes into real lists, once, for the importer.
//

import Foundation

nonisolated extension NoteFormatter {

    // MARK: - Paragraph styles

    static func setBlock(_ style: NoteBlockStyle, in text: AttributedString, selection: Range<AttributedString.Index>) -> NoteEdit {
        var result = text
        let span = offsets(of: selection, in: text)
        var identity = largestIdentity(in: text)
        for line in lineOffsets(touching: span, in: text) {
            identity += 2
            let range = indices(of: line, in: result)
            result[range].presentationIntent = intent(for: style, identity: identity)
            result[range].checklist = nil
        }
        return NoteEdit(text: result, selection: indices(of: span, in: result))
    }

    private static func intent(for style: NoteBlockStyle, identity: Int) -> PresentationIntent? {
        switch style {
        case .body: nil
        case .title: PresentationIntent(.header(level: 1), identity: identity)
        case .heading: PresentationIntent(.header(level: 2), identity: identity)
        case .subheading: PresentationIntent(.header(level: 3), identity: identity)
        case .codeBlock: PresentationIntent(.codeBlock(languageHint: nil), identity: identity)
        case .quote: PresentationIntent(.paragraph, identity: identity, parent: PresentationIntent(.blockQuote, identity: identity + 1))
        }
    }

    // MARK: - Lists

    /// Makes the lines one list of `kind`. When every line already is that kind, or `kind` is
    /// `.none`, the lines leave their list and become Body.
    static func setList(_ kind: NoteListKind, in text: AttributedString, selection: Range<AttributedString.Index>) -> NoteEdit {
        let span = offsets(of: selection, in: text)
        let lines = lineOffsets(touching: span, in: text)
        let alreadyThatKind = lines.allSatisfy { line in
            let range = indices(of: line, in: text)
            guard let first = text[range].runs.first else { return false }
            return NoteFormattingState.listKind(first.presentationIntent, checklist: first.checklist) == kind
        }
        guard kind != .none, !alreadyThatKind else {
            return setBlock(.body, in: text, selection: selection)
        }
        var result = text
        makeList(kind, lines: lines, in: &result)
        return NoteEdit(text: result, selection: indices(of: span, in: result))
    }

    /// Makes `lines` one list: one list identity, numbered items in order. A line that was
    /// already a checklist item keeps its tick.
    private static func makeList(_ kind: NoteListKind, lines: [Range<Int>], in text: inout AttributedString) {
        var identity = largestIdentity(in: text) + 1
        let list = PresentationIntent(kind == .numbered ? .orderedList : .unorderedList, identity: identity)
        for (position, line) in lines.enumerated() {
            identity += 1
            let range = indices(of: line, in: text)
            let tick = text[range].runs.first?.checklist
            text[range].presentationIntent = PresentationIntent(.listItem(ordinal: position + 1), identity: identity, parent: list)
            text[range].checklist = kind == .checklist ? (tick ?? false) : nil
        }
    }

    // MARK: - Helix's typed prefixes (import)

    private enum TypedPrefix {
        case list(NoteListKind, ticked: Bool?)
        case quote
    }

    /// Turns Helix's typed list prefixes into list structure, once, when a note is imported:
    /// "• " and "– " are bulleted, "1. " (any number) numbered, "- [ ] " / "- [x] " checklist
    /// items, and "❝ " a quote. Neighbouring lines of the same kind become one list.
    public static func listsFromTypedPrefixes(in text: AttributedString) -> AttributedString {
        var result = text
        var runOfLines: (kind: NoteListKind, lines: [Range<Int>])?
        var pending: [(kind: NoteListKind, lines: [Range<Int>])] = []
        var quotes: [Range<Int>] = []
        var ticks: [Int: Bool] = [:]
        var removals: [Range<Int>] = []

        let all = 0..<text.characters.count
        for line in lineOffsets(touching: all, in: text) {
            let words = String(text[indices(of: line, in: text)].characters)
            guard let found = typedPrefix(of: words) else {
                if let open = runOfLines { pending.append(open) }
                runOfLines = nil
                continue
            }
            let (prefix, length) = found
            removals.append(line.lowerBound..<(line.lowerBound + length))
            switch prefix {
            case .quote:
                if let open = runOfLines { pending.append(open) }
                runOfLines = nil
                quotes.append(line)
            case .list(let kind, let ticked):
                if let ticked { ticks[line.lowerBound] = ticked }
                if runOfLines?.kind == kind {
                    runOfLines?.lines.append(line)
                } else {
                    if let open = runOfLines { pending.append(open) }
                    runOfLines = (kind, [line])
                }
            }
        }
        if let open = runOfLines { pending.append(open) }
        guard !removals.isEmpty else { return text }

        // Structure first, on the original offsets; then the prefixes go, last first.
        for group in pending {
            makeList(group.kind, lines: group.lines, in: &result)
            for line in group.lines {
                if let tick = ticks[line.lowerBound] { result[indices(of: line, in: result)].checklist = tick }
            }
        }
        for line in quotes {
            let identity = largestIdentity(in: result) + 2
            result[indices(of: line, in: result)].presentationIntent = intent(for: .quote, identity: identity)
        }
        for removal in removals.reversed() {
            result.removeSubrange(indices(of: removal, in: result))
        }
        return result
    }

    private static func typedPrefix(of line: String) -> (TypedPrefix, Int)? {
        let fixed: [(String, TypedPrefix)] = [
            ("- [ ] ", .list(.checklist, ticked: false)), ("- [x] ", .list(.checklist, ticked: true)),
            ("- [X] ", .list(.checklist, ticked: true)), ("• ", .list(.bulleted, ticked: nil)),
            ("– ", .list(.bulleted, ticked: nil)), ("❝ ", .quote),
        ]
        for (prefix, kind) in fixed where line.hasPrefix(prefix) {
            return (kind, prefix.count)
        }
        if let match = line.prefixMatch(of: #/\d{1,3}\. /#) {
            return (.list(.numbered, ticked: nil), match.output.count)
        }
        return nil
    }

    // MARK: - Lines

    /// The lines (each with its line break) that `span` touches. A selection that ends right at
    /// the start of a line doesn't take that line too. After a final line break there's one more,
    /// empty line, where a caret at the very end is.
    static func lineOffsets(touching span: Range<Int>, in text: AttributedString) -> [Range<Int>] {
        let chars = Array(text.characters)
        guard !chars.isEmpty else { return [] }
        var lines: [Range<Int>] = []
        var start = 0
        for (offset, character) in chars.enumerated() where character == "\n" {
            lines.append(start..<(offset + 1))
            start = offset + 1
        }
        lines.append(start..<chars.count)
        func line(containing offset: Int) -> Int {
            lines.firstIndex { offset >= $0.lowerBound && offset < $0.upperBound } ?? lines.count - 1
        }
        let first = line(containing: span.lowerBound)
        let last = line(containing: span.isEmpty ? span.lowerBound : span.upperBound - 1)
        return Array(lines[first...max(first, last)])
    }

    /// The largest presentation-intent identity in use, so new paragraphs never share one.
    static func largestIdentity(in text: AttributedString) -> Int {
        text.runs.compactMap { $0.presentationIntent?.components.map(\.identity).max() }.max() ?? 0
    }
}
