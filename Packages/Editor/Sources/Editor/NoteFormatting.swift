//
//  NoteFormatting.swift
//  Editor
//
//  Ported from Helix 1's RichTextFormatActions.swift (Phase 5, file 56): what the formatting
//  toolbar can ask for, and what's active at the caret. Changes from Helix:
//  - One command value (`NoteFormatCommand`) the toolbar sends to whichever editor is open,
//    instead of a struct of closures the editor had to fill in again whenever it changed
//    (closures captured once are how Helix's editors typed into the wrong note).
//  - What's active is a pure, tested rule (`NoteFormattingState(of:selection:)`), not state
//    each text view worked out for itself. Both platforms use it.
//  - Lists are list structure and a checklist item's tick is an attribute (decision
//    2026-11-18). Helix typed prefixes ("• ", "1. ", "- [ ] ", "❝ ") and found them again by
//    matching the text. Its "dashed" list is gone (the importer makes it a bulleted list), and a
//    quote is a block style, not a list.
//  - Paragraph styles are `NoteBlockStyle` (Apple Notes' set: Title, Heading, Subheading, Body,
//    Monospaced, Quote), not text keys like "heading1"; Helix's Title 2 and Caption are gone.
//  - The colour button applies a palette highlight; there's no free text colour.
//  - `insertWikilink` (a link by title) is `insertNoteLink`: file 59 resolves what's typed to a
//    link by id.
//

import Foundation

/// A character style the toolbar toggles.
public nonisolated enum NoteInlineTrait: CaseIterable, Hashable, Sendable {
    case bold, italic, underline, strikethrough, code
}

/// The kind of list a line is in.
public nonisolated enum NoteListKind: CaseIterable, Hashable, Sendable {
    case none, bulleted, numbered, checklist
}

/// Something the formatting toolbar, the Format menu or a shortcut asks the open editor to do.
public nonisolated enum NoteFormatCommand: Hashable, Sendable {
    /// Bold, italic and the rest: on for the whole selection, or off when all of it has it.
    case toggle(NoteInlineTrait)
    /// The paragraph style of the lines in the selection.
    case setBlock(NoteBlockStyle)
    /// Makes the selected lines a list of this kind; `.none` takes them out of any list.
    case setList(NoteListKind)
    /// A palette highlight (`#RRGGBB`), or `nil` to remove it.
    case highlight(String?)
    case insertLink
    /// Starts a link to another note (`[[`), resolved to the note's id when it's chosen.
    case insertNoteLink
    case insertDate
    case comment
    /// An empty table of `rows` body rows and `columns` columns. Markdown notes only: tables
    /// live in Markdown notes as pipe tables (decision AC022DC4).
    case insertTable(rows: Int, columns: Int)
}

/// What's active at the caret or across the selection, so toolbar buttons can show it.
///
/// For a selection, a character style counts only when every character in it has it, as in
/// Notes, Pages and TextEdit: a mixed selection reads as off, so the next press applies the
/// style to all of it. The paragraph style and list are read at the start of the selection,
/// because "every line shares one style" gets confusing on ragged selections and Notes doesn't
/// try either. With no selection, the caret takes the style of the character before it (what
/// the next typed character gets).
public nonisolated struct NoteFormattingState: Equatable, Sendable {
    public var traits: Set<NoteInlineTrait> = []
    public var block: NoteBlockStyle = .body
    public var list: NoteListKind = .none
    /// The selection's highlight, when all of it has the same one.
    public var highlight: String?

    public init(traits: Set<NoteInlineTrait> = [], block: NoteBlockStyle = .body, list: NoteListKind = .none, highlight: String? = nil) {
        self.traits = traits
        self.block = block
        self.list = list
        self.highlight = highlight
    }

    public init(of text: AttributedString, selection: Range<AttributedString.Index>) {
        guard !text.characters.isEmpty else { return }
        let sampled = Self.sampledRange(in: text, selection: selection)
        let runs = text[sampled].runs.filter { run in
            // A picture carries no character style.
            text[run.range].picture == nil
        }
        guard let first = runs.first else { return }

        traits = Set(NoteInlineTrait.allCases.filter { trait in
            runs.allSatisfy { Self.has(trait, $0.inlinePresentationIntent, underline: $0.underline) }
        })
        let highlights = Set(runs.map(\.highlight))
        highlight = highlights.count == 1 ? highlights.first ?? nil : nil

        block = NoteBlockStyle(first.presentationIntent)
        list = Self.listKind(first.presentationIntent, checklist: first.checklist)
    }

    /// The characters a selection's state is read from: the selection itself, or for a caret,
    /// the character before it (the first character at the very start).
    private static func sampledRange(in text: AttributedString, selection: Range<AttributedString.Index>) -> Range<AttributedString.Index> {
        guard selection.isEmpty else { return selection }
        let chars = text.characters
        let caret = selection.lowerBound
        if caret > chars.startIndex {
            return chars.index(before: caret)..<caret
        }
        return caret..<chars.index(after: caret)
    }

    private static func has(_ trait: NoteInlineTrait, _ intent: InlinePresentationIntent?, underline: Bool?) -> Bool {
        let intent = intent ?? []
        return switch trait {
        case .bold: intent.contains(.stronglyEmphasized)
        case .italic: intent.contains(.emphasized)
        case .strikethrough: intent.contains(.strikethrough)
        case .code: intent.contains(.code)
        case .underline: underline == true
        }
    }

    /// The innermost list a line is in.
    static func listKind(_ intent: PresentationIntent?, checklist: Bool?) -> NoteListKind {
        for component in intent?.components ?? [] {
            switch component.kind {
            case .orderedList: return .numbered
            case .unorderedList: return checklist == nil ? .bulleted : .checklist
            default: continue
            }
        }
        return .none
    }
}

// MARK: - Names people see

public nonisolated extension NoteBlockStyle {
    /// The paragraph style's name, as in Apple Notes' Format menu.
    var displayName: String {
        switch self {
        case .title: String(localized: "Title", bundle: .module)
        case .heading: String(localized: "Heading", bundle: .module)
        case .subheading: String(localized: "Subheading", bundle: .module)
        case .body: String(localized: "Body", bundle: .module)
        case .codeBlock: String(localized: "Code Block", bundle: .module)
        case .quote: String(localized: "Quote", bundle: .module)
        }
    }

    /// Every style, in menu order.
    static let menuOrder: [NoteBlockStyle] = [.title, .heading, .subheading, .body, .codeBlock, .quote]
}

public nonisolated extension NoteListKind {
    var displayName: String {
        switch self {
        case .none: String(localized: "No List", bundle: .module)
        case .bulleted: String(localized: "Bulleted List", bundle: .module)
        case .numbered: String(localized: "Numbered List", bundle: .module)
        case .checklist: String(localized: "Checklist", bundle: .module)
        }
    }

    var systemImage: String {
        switch self {
        case .none: "text.alignleft"
        case .bulleted: "list.bullet"
        case .numbered: "list.number"
        case .checklist: "checklist"
        }
    }
}

public nonisolated extension NoteInlineTrait {
    var displayName: String {
        switch self {
        case .bold: String(localized: "Bold", bundle: .module)
        case .italic: String(localized: "Italic", bundle: .module)
        case .underline: String(localized: "Underline", bundle: .module)
        case .strikethrough: String(localized: "Strikethrough", bundle: .module)
        case .code: String(localized: "Code", bundle: .module)
        }
    }

    var systemImage: String {
        switch self {
        case .bold: "bold"
        case .italic: "italic"
        case .underline: "underline"
        case .strikethrough: "strikethrough"
        case .code: "chevron.left.forwardslash.chevron.right"
        }
    }
}
