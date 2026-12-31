//
//  MarkdownFormatter.swift
//  Editor
//
//  Ported from Helix 1's MarkdownFormattingActions.swift and the line-prefix helpers in
//  MarkdownEditorView.swift (Phase 5, file 72): the formatting toolbar's commands as edits to
//  Markdown text, and what's active at the caret. Markdown notes share the rich editor's one
//  fixed toolbar (`NoteFormatToolbar`, file 64) through `NoteEditorController`; what Markdown
//  can't hold (underline, highlights, comments) is reported as unsupported and greyed out.
//  Changes from Helix:
//  - Pure functions on the text and selection, tested; Helix found the key window's text view
//    by walking its views and edited it directly.
//  - Toggling works from inside the marks too: with "bold" selected in "**bold**", Bold takes
//    the marks off. Helix only unwrapped when the selection included the marks.
//  - Lists toggle off when every selected line is already that kind, as in the rich editor,
//    and numbered lists count up (Helix wrote "1. " on every line).
//  - A note link starts `[[`, which opens the suggestions (file 71); Helix inserted
//    `[[Note Title]]` with the title found later by name.
//  - The date is written in the person's own date format (Helix used a fixed medium style).
//  Dropped: the templates (Meeting notes is a dropped type, and templates may not write their
//  prompts in as text; Daily notes come with Phase 7), the custom find-and-replace bar
//  (the text view's own find bar, ⌘F, does find and replace), and Helix's toolbar itself,
//  which `MarkdownEditorView` defined but never showed.
//

import Foundation

/// A Markdown edit: the new text and where the selection goes (UTF-16, like the text views).
public nonisolated struct MarkdownEdit: Equatable, Sendable {
    public var text: String
    public var selection: NSRange

    public init(text: String, selection: NSRange) {
        self.text = text
        self.selection = selection
    }
}

public nonisolated enum MarkdownFormatter {

    /// Whether Markdown can do `command`. Underline, highlights and comments have no Markdown.
    public static func supports(_ command: NoteFormatCommand) -> Bool {
        switch command {
        case .toggle(.underline), .highlight, .comment: false
        default: true
        }
    }

    /// `command` applied to `text` with `selection`; `nil` when Markdown can't do it.
    public static func apply(_ command: NoteFormatCommand, to text: String, selection: NSRange,
                             now: Date = .now) -> MarkdownEdit? {
        guard supports(command) else { return nil }
        switch command {
        case .toggle(let trait): return toggle(trait, in: text, selection: selection)
        case .setBlock(let style): return setBlock(style, in: text, selection: selection)
        case .setList(let kind): return setList(kind, in: text, selection: selection)
        case .insertLink: return insertLink(in: text, selection: selection)
        case .insertNoteLink: return insert("[[", into: text, replacing: selection)
        case .insertDate: return insert(NoteFormatter.dateText(now), into: text, replacing: selection)
        case .insertTable(let rows, let columns):
            let before = (text as NSString).substring(to: selection.location)
            return insert(MarkdownTable.insertion(MarkdownTable.make(rows: rows, columns: columns), after: before),
                          into: text, replacing: selection)
        case .highlight, .comment: return nil
        }
    }

    // MARK: - Character styles

    private static func marker(for trait: NoteInlineTrait) -> String {
        switch trait {
        case .bold: "**"
        case .italic: "*"
        case .strikethrough: "~~"
        case .code: "`"
        case .underline: ""
        }
    }

    /// Wraps the selection in the trait's marks, or takes them off when it has them (marks
    /// inside or just around the selection). With nothing selected, an empty pair with the caret
    /// between. Code over several lines becomes a fenced block.
    static func toggle(_ trait: NoteInlineTrait, in text: String, selection: NSRange) -> MarkdownEdit? {
        let mark = marker(for: trait)
        guard !mark.isEmpty else { return nil }
        let source = text as NSString
        let selected = source.substring(with: selection)
        let length = (mark as NSString).length

        if trait == .code, selected.contains("\n") {
            let block = "```\n" + selected + "\n```"
            return replacing(selection, with: block, in: text, select: NSRange(location: selection.location + 4, length: (selected as NSString).length))
        }
        if selection.length == 0 {
            return replacing(selection, with: mark + mark, in: text, select: NSRange(location: selection.location + length, length: 0))
        }
        // Marks inside the selection: "**bold**" selected.
        if selected.hasPrefix(mark), selected.hasSuffix(mark), (selected as NSString).length >= 2 * length,
           !(trait == .italic && selected.hasPrefix("**")) {
            let inner = (selected as NSString).substring(with: NSRange(location: length, length: (selected as NSString).length - 2 * length))
            return replacing(selection, with: inner, in: text, select: NSRange(location: selection.location, length: (inner as NSString).length))
        }
        // Marks just around it: "bold" selected in "**bold**".
        let before = NSRange(location: selection.location - length, length: length)
        let after = NSRange(location: NSMaxRange(selection), length: length)
        if before.location >= 0, NSMaxRange(after) <= source.length,
           source.substring(with: before) == mark, source.substring(with: after) == mark,
           !(trait == .italic && isDoubled(mark, around: selection, in: source)) {
            let whole = NSRange(location: before.location, length: selection.length + 2 * length)
            return replacing(whole, with: selected, in: text, select: NSRange(location: before.location, length: selection.length))
        }
        return replacing(selection, with: mark + selected + mark, in: text,
                         select: NSRange(location: selection.location + length, length: selection.length))
    }

    /// Whether the `*` around a selection is part of a `**` (bold, not italic).
    private static func isDoubled(_ mark: String, around selection: NSRange, in source: NSString) -> Bool {
        let beforeTwo = NSRange(location: selection.location - 2, length: 2)
        return beforeTwo.location >= 0 && source.substring(with: beforeTwo) == mark + mark
    }

    // MARK: - Lines

    /// Every line mark the toolbar sets, longest first, so "### " isn't read as "# ".
    /// (A computed property: a `Regex` isn't `Sendable`, so it can't be a stored static.)
    private static var linePattern: Regex<Substring> {
        #/^(?:#{1,6}[ \t]+|>[ \t]?|[ \t]*(?:[-*+]|\d+[.)])[ \t]+(?:\[[ xX]\][ \t]+)?)/#
    }

    /// The selected lines given `style`: a heading's `#`s, a quote's `>`, or no mark (Body);
    /// Monospaced fences the lines as a code block. Other line marks come off first.
    static func setBlock(_ style: NoteBlockStyle, in text: String, selection: NSRange) -> MarkdownEdit {
        if style == .codeBlock {
            let lines = (text as NSString).lineRange(for: selection)
            var body = (text as NSString).substring(with: lines)
            let endsWithBreak = body.hasSuffix("\n")
            if endsWithBreak { body.removeLast() }
            let block = "```\n" + body + "\n```" + (endsWithBreak ? "\n" : "")
            return replacing(lines, with: block, in: text, select: NSRange(location: lines.location + 4, length: (body as NSString).length))
        }
        let prefix = switch style {
        case .title: "# "
        case .heading: "## "
        case .subheading: "### "
        case .quote: "> "
        case .body, .codeBlock: ""
        }
        return mapLines(in: text, selection: selection) { _, line in prefix + stripped(line) }
    }

    /// The selected lines made a list of `kind` (numbered lines count up), or taken out of any
    /// list with `.none` or when they're all that kind already.
    static func setList(_ kind: NoteListKind, in text: String, selection: NSRange) -> MarkdownEdit {
        let lines = selectedLines(in: text, selection: selection).filter { !$0.isEmpty }
        let alreadyThatKind = !lines.isEmpty && lines.allSatisfy { listKind(of: $0) == kind }
        let target: NoteListKind = alreadyThatKind ? .none : kind
        var number = 0
        return mapLines(in: text, selection: selection) { _, line in
            let words = stripped(line)
            switch target {
            case .none: return words
            case .bulleted: return "- " + words
            case .checklist: return "- [ ] " + words
            case .numbered:
                number += 1
                return "\(number). " + words
            }
        }
    }

    private static func stripped(_ line: String) -> String {
        guard let match = line.prefixMatch(of: linePattern) else { return line }
        return String(line[match.range.upperBound...])
    }

    private static func listKind(of line: String) -> NoteListKind {
        if line.prefixMatch(of: #/[ \t]*[-*+][ \t]+\[[ xX]\][ \t]+/#) != nil { return .checklist }
        if line.prefixMatch(of: #/[ \t]*\d+[.)][ \t]+/#) != nil { return .numbered }
        if line.prefixMatch(of: #/[ \t]*[-*+][ \t]+/#) != nil { return .bulleted }
        return .none
    }

    private static func selectedLines(in text: String, selection: NSRange) -> [String] {
        let range = (text as NSString).lineRange(for: selection)
        var lines = (text as NSString).substring(with: range).components(separatedBy: "\n")
        if lines.count > 1, lines.last == "" { lines.removeLast() }
        return lines
    }

    /// Rewrites each selected line (empty lines are left alone) and keeps the caret on the same
    /// words, or selects the rewritten lines when several were selected.
    private static func mapLines(in text: String, selection: NSRange, _ transform: (Int, String) -> String) -> MarkdownEdit {
        let source = text as NSString
        let range = source.lineRange(for: selection)
        let block = source.substring(with: range)
        var lines = block.components(separatedBy: "\n")
        let trailingBreak = lines.count > 1 && lines.last == ""
        if trailingBreak { lines.removeLast() }
        let oldFirst = lines.first ?? ""
        let rewritten = lines.enumerated().map { index, line in line.isEmpty ? line : transform(index, line) }
        let replacement = rewritten.joined(separator: "\n") + (trailingBreak ? "\n" : "")
        let newText = source.replacingCharacters(in: range, with: replacement)
        let selected: NSRange
        if selection.length == 0 {
            let shift = (rewritten.first.map { $0 as NSString }?.length ?? 0) - (oldFirst as NSString).length
            selected = NSRange(location: max(range.location, selection.location + shift), length: 0)
        } else {
            let length = (replacement as NSString).length - (trailingBreak ? 1 : 0)
            selected = NSRange(location: range.location, length: length)
        }
        return MarkdownEdit(text: newText, selection: selected)
    }

    // MARK: - Inserting

    /// `[words](https://)` with the address selected, ready to type over.
    private static func insertLink(in text: String, selection: NSRange) -> MarkdownEdit {
        let selected = (text as NSString).substring(with: selection)
        let label = selected.isEmpty ? String(localized: "Link", bundle: .module) : selected
        let placeholder = "https://"
        let link = "[" + label + "](" + placeholder + ")"
        let address = NSRange(location: selection.location + (label as NSString).length + 3, length: (placeholder as NSString).length)
        return replacing(selection, with: link, in: text, select: address)
    }

    private static func insert(_ snippet: String, into text: String, replacing selection: NSRange) -> MarkdownEdit {
        replacing(selection, with: snippet, in: text,
                  select: NSRange(location: selection.location + (snippet as NSString).length, length: 0))
    }

    private static func replacing(_ range: NSRange, with replacement: String, in text: String, select: NSRange) -> MarkdownEdit {
        MarkdownEdit(text: (text as NSString).replacingCharacters(in: range, with: replacement), selection: select)
    }

    // MARK: - What's active

    /// What's active at the caret or across the selection, for the toolbar: the character
    /// styles whose spans hold the whole selection, and the line's style and list.
    public static func state(of text: String, selection: NSRange) -> NoteFormattingState {
        guard !text.isEmpty else { return NoteFormattingState() }
        let spans = MarkdownStyle.spans(in: text)
        func covers(_ span: MarkdownStyleSpan) -> Bool {
            selection.length == 0
                ? span.range.location <= selection.location && selection.location <= NSMaxRange(span.range) && span.range.length > 0
                : NSIntersectionRange(span.range, selection) == selection
        }
        var traits: Set<NoteInlineTrait> = []
        for span in spans where covers(span) {
            switch span.kind {
            case .bold: traits.insert(.bold)
            case .italic: traits.insert(.italic)
            case .strikethrough: traits.insert(.strikethrough)
            case .code: traits.insert(.code)
            default: break
            }
        }
        let line = (text as NSString).substring(with: (text as NSString).lineRange(for: NSRange(location: selection.location, length: 0)))
        let block: NoteBlockStyle =
            line.hasPrefix("### ") || line.hasPrefix("#### ") ? .subheading
            : line.hasPrefix("## ") ? .heading
            : line.hasPrefix("# ") ? .title
            : line.hasPrefix(">") ? .quote
            : .body
        return NoteFormattingState(traits: traits, block: block, list: listKind(of: line))
    }
}
