//
//  NoteTextAttributes.swift
//  Editor
//
//  Spike 0.5: what a rich-text note stores. The text is a Foundation `AttributedString` whose
//  formatting is *semantic*, so it reads the same on the Mac and the iPhone and follows the
//  person's theme and text size:
//  - Foundation's presentation intents: bold, italic, code and strikethrough
//    (`inlinePresentationIntent`); headings, lists, quotes and code blocks (`presentationIntent`);
//    links (`link`).
//  - NorthTrace's own attributes, below: a picture (an attachment character carrying the
//    picture's id), a comment and a highlight.
//  Helix stored RTF, whose fonts are platform objects (an NSFont doesn't exist on the iPhone),
//  with comments in a JSON block appended after the RTF, pictures as `[helix-image:UUID]` text
//  markers, and an RTFD variant its own comment says corrupted large documents.
//

import Foundation

/// NorthTrace's own text attributes. Every one is Codable, so it's stored with the text.
public nonisolated enum NoteTextAttributes {

    /// Marks an attachment character (U+FFFC) as the picture with this id (a `NoteAttachment`).
    /// The picture's bytes live in the attachment row, never in the text.
    public enum PictureAttribute: CodableAttributedStringKey {
        public typealias Value = UUID
        public static let name = "northTrace.picture"
    }

    /// A comment on a run of text, shown in the margin.
    public enum CommentAttribute: CodableAttributedStringKey {
        public typealias Value = String
        public static let name = "northTrace.comment"
    }

    /// A highlight, as one of the palette's `#RRGGBB` colours (see `HexColor`). It's also what
    /// the toolbar's colour button applies: NorthTrace has no free text colour (decision
    /// 2026-11-18), because a chosen colour can't follow the theme's light and dark.
    public enum HighlightAttribute: CodableAttributedStringKey {
        public typealias Value = String
        public static let name = "northTrace.highlight"
    }

    /// Underlined text (⌘U). Foundation's inline presentation intents have no underline, so
    /// NorthTrace keeps its own (decision 2026-11-18).
    public enum UnderlineAttribute: CodableAttributedStringKey {
        public typealias Value = Bool
        public static let name = "northTrace.underline"
    }

    /// Marks a list item as a checklist item; the value is whether it's ticked. The list itself
    /// is Foundation's list structure (`PresentationIntent`), never typed prefixes like
    /// Helix's "- [ ] " (decision 2026-11-18).
    public enum ChecklistAttribute: CodableAttributedStringKey {
        public typealias Value = Bool
        public static let name = "northTrace.checklist"
    }
}

/// Every attribute a stored note may carry: Foundation's (links and presentation intents) and
/// NorthTrace's. Encoding and decoding use this scope, so nothing else is kept.
public nonisolated struct NoteTextScope: AttributeScope {
    public let picture: NoteTextAttributes.PictureAttribute
    public let comment: NoteTextAttributes.CommentAttribute
    public let highlight: NoteTextAttributes.HighlightAttribute
    public let underline: NoteTextAttributes.UnderlineAttribute
    public let checklist: NoteTextAttributes.ChecklistAttribute
    public let foundation: AttributeScopes.FoundationAttributes
}

public nonisolated extension AttributeScopes {
    var northTrace: NoteTextScope.Type { NoteTextScope.self }
}

public nonisolated extension AttributeDynamicLookup {
    subscript<T: AttributedStringKey>(dynamicMember keyPath: KeyPath<NoteTextScope, T>) -> T {
        self[T.self]
    }
}
