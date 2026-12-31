//
//  NoteFormatter+Return.swift
//  Editor
//
//  Ported from the Return handling in Helix 1's RichTextEditorView.swift and
//  RichTextCodec.nextChecklistLine (Phase 5, file 58): what Return does in a rich-text note.
//  Changes from Helix:
//  - In a list, Return starts the next item of the same list and the numbers follow (they're
//    list structure, so they renumber). Helix typed the next prefix ("4. ", "• ", "- [ ] ").
//  - Return on an empty item leaves the list and keeps no marker, as in Apple Notes. Helix
//    added a line break and left the empty "• " or "- [ ] " behind.
//  - Return at the end of a heading starts a Body line. Helix decided by the font's point size
//    (30 and 24 pt), and skipped the drop for a heading on the note's first line.
//

import Foundation

nonisolated extension NoteFormatter {

    /// What Return does at `selection`, or `nil` for a plain line break.
    public static func returnKey(in text: AttributedString, selection: Range<AttributedString.Index>) -> NoteEdit? {
        let span = offsets(of: selection, in: text)
        guard let lineSpan = lineOffsets(touching: span.lowerBound..<span.lowerBound, in: text).first else { return nil }
        let line = indices(of: lineSpan, in: text)
        guard let first = text[line].runs.first else { return nil }
        let paragraph = NoteParagraph(intent: first.presentationIntent, checklist: first.checklist)

        if NoteFormattingState.listKind(paragraph.intent, checklist: paragraph.checklist) != .none {
            let words = NoteBodyCodec.plainText(AttributedString(text[line])).trimmingCharacters(in: .whitespacesAndNewlines)
            return words.isEmpty
                ? leaveList(text, line: line, caret: span.lowerBound)
                : nextItem(text, replacing: span, in: paragraph)
        }
        let atLineEnd = span.upperBound >= lineSpan.upperBound - (endsWithBreak(text, lineSpan) ? 1 : 0)
        switch NoteBlockStyle(paragraph.intent) {
        case .title, .heading, .subheading:
            return atLineEnd ? breakLine(text, replacing: span, keeping: paragraph, next: .body) : nil
        default:
            return nil
        }
    }

    // MARK: - Lists

    /// An empty item: the line leaves its list and becomes Body; no line break is added.
    private static func leaveList(_ text: AttributedString, line: Range<AttributedString.Index>, caret: Int) -> NoteEdit {
        var result = text
        let span = offsets(of: line, in: text)
        let range = indices(of: span, in: result)
        result[range].presentationIntent = nil
        result[range].checklist = nil
        return NoteEdit(text: result, selection: indices(of: caret..<caret, in: result), typingParagraph: .body)
    }

    /// Splits the item at the caret; the rest becomes the next item of the same list (a new
    /// checklist item starts unticked), and the list is renumbered.
    private static func nextItem(_ text: AttributedString, replacing span: Range<Int>, in paragraph: NoteParagraph) -> NoteEdit? {
        guard let list = paragraph.intent?.components.first(where: { $0.kind == .orderedList || $0.kind == .unorderedList })
        else { return nil }
        let item = NoteParagraph(
            intent: PresentationIntent(.listItem(ordinal: 0), identity: largestIdentity(in: text) + 1,
                                       parent: PresentationIntent(list.kind, identity: list.identity)),
            checklist: paragraph.checklist == nil ? nil : false
        )
        var edit = breakLine(text, replacing: span, keeping: paragraph, next: item)
        renumber(list: list.identity, in: &edit.text)
        return edit
    }

    /// Numbers every list's items 1, 2, 3… (after typing, items arrive unnumbered).
    public static func renumberingLists(in text: AttributedString) -> AttributedString {
        let lists = Set(text.runs.compactMap { run in
            run.presentationIntent?.components.first { $0.kind == .orderedList || $0.kind == .unorderedList }?.identity
        })
        guard !lists.isEmpty else { return text }
        var result = text
        for list in lists { renumber(list: list, in: &result) }
        return result
    }

    /// Numbers a list's items 1, 2, 3… in the order they appear.
    static func renumber(list identity: Int, in text: inout AttributedString) {
        let all = 0..<text.characters.count
        var ordinal = 0
        for line in lineOffsets(touching: all, in: text) {
            let range = indices(of: line, in: text)
            guard let intent = text[range].runs.first?.presentationIntent,
                  let parent = intent.components.first(where: { $0.identity == identity }),
                  let item = intent.components.first(where: { if case .listItem = $0.kind { true } else { false } })
            else { continue }
            ordinal += 1
            text[range].presentationIntent = PresentationIntent(.listItem(ordinal: ordinal), identity: item.identity,
                                                                parent: PresentationIntent(parent.kind, identity: parent.identity))
        }
    }

    // MARK: - Line breaks

    /// Replaces the selection with a line break: the line before keeps `paragraph`, the line
    /// after gets `next`. On a new, empty last line, `next` is what the next typed text gets.
    private static func breakLine(_ text: AttributedString, replacing span: Range<Int>,
                                  keeping paragraph: NoteParagraph, next: NoteParagraph) -> NoteEdit {
        var result = text
        var lineBreak = AttributedString("\n")
        lineBreak.presentationIntent = paragraph.intent
        lineBreak.checklist = paragraph.checklist
        result.replaceSubrange(indices(of: span, in: result), with: lineBreak)

        let caret = span.lowerBound + 1
        if let after = lineOffsets(touching: caret..<caret, in: result).first, !after.isEmpty {
            let range = indices(of: after, in: result)
            result[range].presentationIntent = next.intent
            result[range].checklist = next.checklist
        }
        let isEmptyLastLine = caret == result.characters.count
        return NoteEdit(text: result, selection: indices(of: caret..<caret, in: result),
                        typingParagraph: isEmptyLastLine ? next : nil)
    }

    private static func endsWithBreak(_ text: AttributedString, _ line: Range<Int>) -> Bool {
        guard !line.isEmpty else { return false }
        let last = text.characters.index(text.startIndex, offsetBy: line.upperBound - 1)
        return text.characters[last] == "\n"
    }
}
