//
//  MarkdownPatterns.swift
//  Editor
//
//  Ported from Helix 1's MarkdownPatterns.swift (Phase 5, file 55). The patterns the Markdown
//  editor and reader look for in text. Changes from Helix:
//  - Typed Swift `Regex` with a tested helper, not pattern strings each caller compiled into an
//    `NSRegularExpression`. Shared by both platforms: the phone reads Markdown notes too.
//  - A typed link (`[[Title]]`) is only what someone types: file 59 resolves it to a link by id
//    (`northtrace://note/<id>`, SyncResolver), so renaming a note never breaks it. It can't span
//    lines or be blank. Helix's pattern matched across line breaks.
//  - Dropped `wikilink` (the copy without a capture group; nothing used it) and the second copy
//    in RichTextCodec.
//  - Dropped `dueDate`: it highlighted only `>2026-11-20`, which Helix's task extractor calls
//    its legacy syntax, while the extractor also takes `>tomorrow`, `>Friday`, `>in 3 days`. The
//    editor will highlight what the extractor's own marker rule finds (file 78).
//

import Foundation

public nonisolated enum MarkdownPatterns {

    /// A `[[title]]` someone typed, before it's resolved to a note.
    public struct TypedLink: Equatable, Sendable {
        /// The whole `[[…]]`, brackets included.
        public let range: Range<String.Index>
        /// The title inside, trimmed.
        public let title: String
    }

    /// `[[title]]` on one line; the title has no brackets in it.
    public static var typedLink: Regex<(Substring, Substring)> {
        /\[\[([^\[\]\n]+)\]\]/
    }

    /// Every typed link in `text`, in order. Blank titles (`[[  ]]`) aren't links.
    public static func typedLinks(in text: String) -> [TypedLink] {
        text.matches(of: typedLink).compactMap { match in
            let title = match.output.1.trimmingCharacters(in: .whitespaces)
            return title.isEmpty ? nil : TypedLink(range: match.range, title: title)
        }
    }
}
