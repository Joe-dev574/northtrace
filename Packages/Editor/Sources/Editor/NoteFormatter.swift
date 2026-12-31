//
//  NoteFormatter.swift
//  Editor
//
//  Ported from Helix 1's NoteEditorFormatting.swift (Phase 5, file 57): what each formatting
//  command does to a note's text. Pure: it takes the stored body and the selection and returns
//  the new body and selection, so both platforms share it and it's tested without a text view.
//  Paragraph styles and lists are in NoteFormatter+Paragraphs. Changes from Helix:
//  - One press gives one result for the whole selection: bold when any of it isn't bold,
//    plain when all of it is (`NoteFormattingState`'s rule). Helix flipped each run on its own,
//    so a half-bold selection swapped its bold and plain parts.
//  - Formatting is meaning (inline presentation intents, NorthTrace's attributes), never fonts
//    or colours; each platform draws it from the system text styles.
//  - A comment needs selected text. Helix inserted a 💬 character for a comment on nothing,
//    which put data in the text.
//  - The date is inserted in the person's own date format, without Helix's square brackets.
//

import Foundation

/// The result of a formatting command.
public nonisolated struct NoteEdit: Equatable, Sendable {
    public var text: AttributedString
    public var selection: Range<AttributedString.Index>
    /// With nothing selected, the character styles the next typed text gets.
    public var typingTraits: Set<NoteInlineTrait>?
    /// The paragraph the next typed text belongs to, when the caret is on a new, still empty
    /// last line (which has no characters to carry it yet).
    public var typingParagraph: NoteParagraph?
}

/// A line's paragraph style and list membership, as stored.
public nonisolated struct NoteParagraph: Equatable, Sendable {
    public var intent: PresentationIntent?
    /// Set on a checklist item: whether it's ticked.
    public var checklist: Bool?

    public static let body = NoteParagraph(intent: nil, checklist: nil)
}

public nonisolated enum NoteFormatter {

    /// Applies a command that changes the text directly. Commands that first ask the person
    /// for something (a link, a note to link to, a comment) return `nil`; the editor shows its
    /// prompt and then calls `addComment` or the link functions (file 59).
    public static func apply(_ command: NoteFormatCommand, to text: AttributedString,
                             selection: Range<AttributedString.Index>, now: Date = .now) -> NoteEdit? {
        switch command {
        case .toggle(let trait): toggle(trait, in: text, selection: selection)
        case .setBlock(let style): setBlock(style, in: text, selection: selection)
        case .setList(let kind): setList(kind, in: text, selection: selection)
        case .highlight(let hex): highlight(hex, in: text, selection: selection)
        case .insertDate: insert(dateText(now), into: text, replacing: selection)
        case .insertLink, .insertNoteLink, .comment: nil
        // Compose notes have no tables in the first release (decision AC022DC4).
        case .insertTable: nil
        }
    }

    // MARK: - Character styles

    static func toggle(_ trait: NoteInlineTrait, in text: AttributedString, selection: Range<AttributedString.Index>) -> NoteEdit {
        let isOn = NoteFormattingState(of: text, selection: selection).traits.contains(trait)
        guard !selection.isEmpty else {
            // Nothing selected: the next typed text gets the style, as in every Mac text editor.
            var typing = NoteFormattingState(of: text, selection: selection).traits
            if isOn { typing.remove(trait) } else { typing.insert(trait) }
            return NoteEdit(text: text, selection: selection, typingTraits: typing)
        }
        var result = text
        let span = offsets(of: selection, in: text)
        let range = indices(of: span, in: result)
        let runs = result[range].runs.map { ($0.range, $0.inlinePresentationIntent) }
        for (runRange, intent) in runs {
            switch trait {
            case .underline:
                result[runRange].underline = isOn ? nil : true
            default:
                var updated = intent ?? []
                let flag = inlineFlag(for: trait)
                if isOn { updated.remove(flag) } else { updated.insert(flag) }
                result[runRange].inlinePresentationIntent = updated.isEmpty ? nil : updated
            }
        }
        return NoteEdit(text: result, selection: indices(of: span, in: result))
    }

    private static func inlineFlag(for trait: NoteInlineTrait) -> InlinePresentationIntent {
        switch trait {
        case .bold: .stronglyEmphasized
        case .italic: .emphasized
        case .strikethrough: .strikethrough
        case .code: .code
        case .underline: []
        }
    }

    // MARK: - Highlights and comments

    /// Highlights the selection with a palette colour (`#RRGGBB`), or removes it with `nil`.
    /// Needs selected text.
    static func highlight(_ hex: String?, in text: AttributedString, selection: Range<AttributedString.Index>) -> NoteEdit? {
        guard !selection.isEmpty else { return nil }
        var result = text
        let span = offsets(of: selection, in: text)
        result[indices(of: span, in: result)].highlight = hex
        return NoteEdit(text: result, selection: indices(of: span, in: result))
    }

    /// Puts a comment on the selected text, or removes it with blank text. Needs selected text.
    public static func addComment(_ comment: String, to text: AttributedString, selection: Range<AttributedString.Index>) -> NoteEdit? {
        guard !selection.isEmpty else { return nil }
        let trimmed = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        var result = text
        let span = offsets(of: selection, in: text)
        result[indices(of: span, in: result)].comment = trimmed.isEmpty ? nil : trimmed
        return NoteEdit(text: result, selection: indices(of: span, in: result))
    }

    // MARK: - Inserting

    /// Today's date and time in the person's own format (short time, abbreviated date).
    static func dateText(_ date: Date, locale: Locale = .current, calendar: Calendar = .current, timeZone: TimeZone = .current) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale, calendar: calendar, timeZone: timeZone))
    }

    /// Replaces the selection with `words`, which take the paragraph style of where they go;
    /// the caret ends after them.
    static func insert(_ words: String, into text: AttributedString, replacing selection: Range<AttributedString.Index>) -> NoteEdit {
        var result = text
        let span = offsets(of: selection, in: text)
        var inserted = AttributedString(words)
        if span.lowerBound > 0 {
            let before = result.characters.index(result.startIndex, offsetBy: span.lowerBound - 1)
            inserted.presentationIntent = result[before..<result.characters.index(after: before)].presentationIntent
        }
        result.replaceSubrange(indices(of: span, in: result), with: inserted)
        let end = span.lowerBound + inserted.characters.count
        return NoteEdit(text: result, selection: indices(of: end..<end, in: result))
    }

    /// Puts a picture at the selection, on a line of its own, with the caret on the line after
    /// it, as Notes does. The picture must already be stored on the note (its id).
    public static func insertPicture(_ id: UUID, into text: AttributedString, replacing selection: Range<AttributedString.Index>) -> NoteEdit {
        var result = text
        let span = offsets(of: selection, in: text)
        let chars = Array(text.characters)
        let needsBreakBefore = span.lowerBound > 0 && chars[span.lowerBound - 1] != "\n"
        var picture = AttributedString(needsBreakBefore ? "\n" : "")
        picture += NoteBodyCodec.pictureAnchor(id)
        picture += AttributedString("\n")
        result.replaceSubrange(indices(of: span, in: result), with: picture)
        let caret = span.lowerBound + picture.characters.count
        return NoteEdit(text: result, selection: indices(of: caret..<caret, in: result))
    }

    /// Takes picture `id` out of the text (every place it appears), keeping the caret where it
    /// was, moved back by what was removed before it. `nil` when the text doesn't show it.
    public static func removePicture(_ id: UUID, from text: AttributedString, selection: Range<AttributedString.Index>) -> NoteEdit? {
        let anchors = text.runs[\.picture].compactMap { value, range in value == id ? range : nil }
        guard !anchors.isEmpty else { return nil }
        let caret = offsets(of: selection, in: text).lowerBound
        let removedBefore = anchors.reduce(0) { total, range in
            let span = offsets(of: range, in: text)
            return total + max(0, min(span.upperBound, caret) - span.lowerBound)
        }
        let result = NoteBodyCodec.removingPicture(id, from: text)
        let position = min(caret - removedBefore, result.characters.count)
        return NoteEdit(text: result, selection: indices(of: position..<position, in: result))
    }

    // MARK: - Positions

    /// A selection as character offsets, which stay meaningful after the text changes.
    static func offsets(of range: Range<AttributedString.Index>, in text: AttributedString) -> Range<Int> {
        let chars = text.characters
        let lower = chars.distance(from: chars.startIndex, to: range.lowerBound)
        return lower..<(lower + chars.distance(from: range.lowerBound, to: range.upperBound))
    }

    static func indices(of offsets: Range<Int>, in text: AttributedString) -> Range<AttributedString.Index> {
        let chars = text.characters
        let count = chars.count
        let lower = chars.index(chars.startIndex, offsetBy: min(max(offsets.lowerBound, 0), count))
        let upper = chars.index(chars.startIndex, offsetBy: min(max(offsets.upperBound, 0), count))
        return lower..<upper
    }
}
