//
//  NoteTextStyle.swift
//  Editor
//
//  Spike 0.5: which text style a run of a stored note is shown in. The stored text only says
//  what a run *is* (a heading, a code block, bold); each platform turns this into its own fonts
//  from the system text styles, so Dynamic Type and the person's text size apply. Pure, so the
//  Mac editor and the iPhone renderer agree.
//

import Foundation

/// How a paragraph is shown, from its `presentationIntent`.
public nonisolated enum NoteBlockStyle: Hashable, Sendable {
    case body
    /// A level 1 heading.
    case title
    /// A level 2 heading.
    case heading
    /// A level 3 heading or deeper.
    case subheading
    case codeBlock
    case quote

    public init(_ intent: PresentationIntent?) {
        let kinds = intent?.components.map(\.kind) ?? []
        // The innermost component decides (a heading inside a quote is still a heading).
        for kind in kinds {
            switch kind {
            case .header(let level):
                self = level <= 1 ? .title : level == 2 ? .heading : .subheading
                return
            case .codeBlock:
                self = .codeBlock
                return
            case .blockQuote:
                self = .quote
                return
            default:
                continue
            }
        }
        self = .body
    }

    /// Headings are bold by their style, so a bold font in a heading isn't stored as "bold".
    public var isBoldByStyle: Bool {
        switch self {
        case .title, .heading, .subheading: true
        case .body, .codeBlock, .quote: false
        }
    }

    /// Code blocks use the monospaced font by their style.
    public var isMonospacedByStyle: Bool { self == .codeBlock }
}

/// The inline formatting a font and its attributes stand for, relative to the paragraph's
/// style. Used when reading text back from an editor, so formatting from the Font menu or
/// pasted from another app is kept as meaning, not as a font.
public nonisolated enum NoteInlineStyle {

    public static func intent(
        bold: Bool, italic: Bool, monospaced: Bool, strikethrough: Bool, in block: NoteBlockStyle
    ) -> InlinePresentationIntent? {
        var intent: InlinePresentationIntent = []
        if bold && !block.isBoldByStyle { intent.insert(.stronglyEmphasized) }
        if italic { intent.insert(.emphasized) }
        if monospaced && !block.isMonospacedByStyle { intent.insert(.code) }
        if strikethrough { intent.insert(.strikethrough) }
        return intent.isEmpty ? nil : intent
    }
}
