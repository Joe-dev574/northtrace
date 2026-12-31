//
//  MarkdownEditing.swift
//  Editor
//
//  The rules behind the Markdown editor (Phase 5, file 71), taken out of Helix 1's
//  MarkdownTextEditorView so both platforms can use them and tests can check them:
//  - `MarkdownStyle.spans(in:)`: what the editor styles as it's typed (decision C7CC4A61: live
//    styling, no preview pane). It returns meaning (a heading, a link, a mark to dim), never
//    fonts or colours; each platform picks those from the system text styles.
//  - `MarkdownEditing.returnKey`: Return carries a list on (bullets, numbers, checklists) and
//    ends it on an empty item. Helix's Markdown editor had no list continuation.
//  - `MarkdownEditing.completeTypedLink`: a chosen `[[` suggestion becomes a Markdown link to
//    the note's id (`[Title](northtrace://note/<id>)`). Helix wrote `[[Title]]` and found the
//    note by its title, so renaming the note broke the link.
//  Changes from Helix's highlighter: the heading and the mark characters are told apart, so
//  the marks can be dimmed; ticked checklist items are marked done; italic no longer matches
//  inside bold. Due dates (`>2026-12-01`) are styled with file 74.
//

import Foundation

/// A stretch of Markdown the editor styles, in UTF-16 offsets (`NSRange`) for the text views.
public nonisolated struct MarkdownStyleSpan: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// A heading line's words; `level` is the number of `#`s.
        case heading(level: Int)
        case bold, italic, strikethrough
        /// Inline code, or a whole fenced block.
        case code
        case quote
        /// A link's label, with where it goes.
        case link(URL)
        /// Characters that are Markdown's marks rather than words: `#`, `**`, list marks, the
        /// brackets and address of a link. The editor shows them faintly.
        case mark
        /// A ticked checklist item's words.
        case done
    }

    public let range: NSRange
    public let kind: Kind

    public init(_ range: NSRange, _ kind: Kind) {
        self.range = range
        self.kind = kind
    }
}

public nonisolated enum MarkdownStyle {

    /// Every span to style in `markdown`, in the order to apply them (later ones win).
    public static func spans(in markdown: String) -> [MarkdownStyleSpan] {
        let text = markdown as NSString
        let all = NSRange(location: 0, length: text.length)
        guard all.length > 0 else { return [] }
        var spans: [MarkdownStyleSpan] = []

        func each(_ pattern: String, options: NSRegularExpression.Options = [], _ body: (NSTextCheckingResult) -> Void) {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return }
            regex.enumerateMatches(in: markdown, range: all) { match, _, _ in match.map(body) }
        }

        // Headings: `#` marks, then the words.
        each(#"^(#{1,6})(\s+)(.+)$"#, options: .anchorsMatchLines) { match in
            let level = match.range(at: 1).length
            spans.append(.init(NSUnionRange(match.range(at: 1), match.range(at: 2)), .mark))
            spans.append(.init(match.range(at: 3), .heading(level: level)))
        }
        // Quotes.
        each(#"^>.*$"#, options: .anchorsMatchLines) { spans.append(.init($0.range, .quote)) }
        // List and checklist marks; a ticked item's words are done.
        each(#"^[ \t]*(?:[-*+]|\d+[.)])[ \t]+(?:\[([ xX])\][ \t]+)?"#, options: .anchorsMatchLines) { match in
            spans.append(.init(match.range, .mark))
            let state = match.range(at: 1)
            if state.location != NSNotFound, text.substring(with: state) != " " {
                let lineEnd = text.lineRange(for: match.range).upperBound
                let end = lineEnd > 0 && text.character(at: lineEnd - 1) == 0x0A ? lineEnd - 1 : lineEnd
                spans.append(.init(NSRange(location: match.range.upperBound, length: end - match.range.upperBound), .done))
            }
        }
        // Emphasis: bold first, then italic outside bold, then strikethrough.
        each(#"(\*\*|__)(?=\S)(.+?)(?<=\S)\1"#) { match in
            spans.append(.init(match.range(at: 2), .bold))
            marks(around: match, inner: 2, into: &spans)
        }
        each(#"(?<![*_\w])([*_])(?=\S)([^*_\n]+?)(?<=\S)\1(?![*_\w])"#) { match in
            spans.append(.init(match.range(at: 2), .italic))
            marks(around: match, inner: 2, into: &spans)
        }
        each(#"(~~)(?=\S)(.+?)(?<=\S)~~"#) { match in
            spans.append(.init(match.range(at: 2), .strikethrough))
            marks(around: match, inner: 2, into: &spans)
        }
        // Links: the label is the link, the brackets and address are marks.
        each(#"\[((?:\\.|[^\]\\\n])+)\]\(([^)\s]+)\)"#) { match in
            guard let url = URL(string: text.substring(with: match.range(at: 2))) else { return }
            spans.append(.init(match.range(at: 1), .link(url)))
            marks(around: match, inner: 1, into: &spans)
        }
        // Code last, so nothing inside it is styled as anything else.
        each(#"`[^`\n]+`"#) { spans.append(.init($0.range, .code)) }
        each(#"^```.*?^```[ \t]*$"#, options: [.anchorsMatchLines, .dotMatchesLineSeparators]) {
            spans.append(.init($0.range, .code))
        }
        return spans
    }

    /// The parts of `match` before and after its group `inner`, as marks.
    private static func marks(around match: NSTextCheckingResult, inner: Int, into spans: inout [MarkdownStyleSpan]) {
        let whole = match.range, words = match.range(at: inner)
        spans.append(.init(NSRange(location: whole.location, length: words.location - whole.location), .mark))
        spans.append(.init(NSRange(location: words.upperBound, length: whole.upperBound - words.upperBound), .mark))
    }
}

public nonisolated enum MarkdownEditing {

    /// What Return does at `caret` (a character offset): on a list or checklist line, a new
    /// item of the same kind (the next number for a numbered list); on an empty item, the mark
    /// is taken away so the list ends. `nil` for an ordinary line (a plain line break).
    public static func returnKey(in text: String, caret: Int) -> (text: String, caret: Int)? {
        let chars = Array(text)
        guard caret >= 0, caret <= chars.count else { return nil }
        var start = caret
        while start > 0, chars[start - 1] != "\n" { start -= 1 }
        var end = caret
        while end < chars.count, chars[end] != "\n" { end += 1 }
        let line = String(chars[start..<end])
        guard let match = line.prefixMatch(of: #/(?<indent>[ \t]*)(?<mark>[-*+]|(?<number>\d+)[.)])[ \t]+(?<box>\[[ xX]\][ \t]+)?/#) else {
            return nil
        }
        let markLength = line.distance(from: line.startIndex, to: match.range.upperBound)
        // Return in the mark itself, or before it, is an ordinary line break.
        guard caret - start >= markLength else { return nil }

        if line[match.range.upperBound...].trimmingCharacters(in: .whitespaces).isEmpty {
            // An empty item: end the list by taking its mark away.
            var result = chars
            result.removeSubrange(start..<(start + markLength))
            return (String(result), start)
        }
        var next = String(match.output.indent)
        if let number = match.output.number.flatMap({ Int($0) }) {
            let punctuation = match.output.mark.last.map(String.init) ?? "."
            next += "\(number + 1)\(punctuation) "
        } else {
            next += "\(match.output.mark) "
        }
        if match.output.box != nil { next += "[ ] " }
        var result = chars
        result.insert(contentsOf: Array("\n" + next), at: caret)
        return (String(result), caret + 1 + next.count)
    }

    /// The text with the typed `[[query` (from `NoteLinks.typedLinkQuery`, and a `]]` right after
    /// it, if typed) replaced by a Markdown link to the chosen note. Returns the caret after it.
    public static func completeTypedLink(_ query: Range<Int>, with url: URL, title: String, in text: String) -> (text: String, caret: Int) {
        let chars = Array(text)
        let closes = query.upperBound + 1 < chars.count && chars[query.upperBound] == "]" && chars[query.upperBound + 1] == "]"
        let span = query.lowerBound..<(closes ? query.upperBound + 2 : query.upperBound)
        let link = Array(MarkdownLinks.link(label: title, url: url))
        var result = chars
        result.replaceSubrange(span, with: link)
        return (String(result), span.lowerBound + link.count)
    }
}
