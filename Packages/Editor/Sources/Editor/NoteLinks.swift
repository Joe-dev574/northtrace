//
//  NoteLinks.swift
//  Editor
//
//  Ported from Helix 1's NoteLinkHandling.swift (Phase 5, file 59): links in a note's text.
//  Changes from Helix:
//  - Pure functions on the stored body, for both platforms, instead of editing whichever
//    text view `insertWikiLinkTemplate` found first in the key window.
//  - A link to a note is an ordinary link to its `northtrace://note/<id>` (built by Core's
//    `SyncResolver.link(toNote:)` and passed in), so renaming the note never breaks it. A typed
//    `[[title]]` is replaced by the chosen note's link (`MarkdownPatterns.typedLinks` finds it).
//  - Web addresses are checked: http, https and mailto only, and a bare "example.com" gets
//    https. Helix accepted any string `URL(string:)` would take.
//  - The backlinks list shows the line holding the link, read from the stored structure; Helix
//    searched the decoded text for "[[Title]]".
//

import Foundation

/// A link found at the selection: where it is, where it goes and its words.
public nonisolated struct NoteLinkRun: Equatable, Sendable {
    public let range: Range<AttributedString.Index>
    public let url: URL
    public let label: String
}

/// A note offered while someone types `[[`: chosen, it becomes a link to `url`.
public nonisolated struct NoteLinkSuggestion: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let title: String
    /// Where the note lives (its folder or project), to tell notes with one title apart.
    public let detail: String
    public let url: URL

    public init(id: UUID, title: String, detail: String, url: URL) {
        self.id = id
        self.title = title
        self.detail = detail
        self.url = url
    }
}

public nonisolated enum NoteLinks {

    // MARK: - Making and removing links

    /// Replaces the selection with `label` linked to `url` (the selection's own words when
    /// `label` is blank). The caret ends after the link; what's typed next isn't linked.
    public static func insertLink(_ url: URL, label: String, into text: AttributedString,
                                  replacing selection: Range<AttributedString.Index>) -> NoteEdit {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let selected = String(text[selection].characters)
        let words = !trimmed.isEmpty ? trimmed : (selected.isEmpty ? url.absoluteString : selected)
        var edit = NoteFormatter.insert(words, into: text, replacing: selection)
        let start = NoteFormatter.offsets(of: selection, in: text).lowerBound
        let linked = NoteFormatter.indices(of: start..<(start + words.count), in: edit.text)
        edit.text[linked].link = url
        return edit
    }

    /// The link at the selection (or just before the caret), whole.
    public static func link(at selection: Range<AttributedString.Index>, in text: AttributedString) -> NoteLinkRun? {
        guard !text.characters.isEmpty else { return nil }
        let span = NoteFormatter.offsets(of: selection, in: text)
        let probe = span.isEmpty ? max(span.lowerBound - 1, 0) : span.lowerBound
        guard probe < text.characters.count else { return nil }
        let probeIndex = NoteFormatter.indices(of: probe..<probe, in: text).lowerBound
        for run in text.runs[\.link] where run.1.contains(probeIndex) {
            guard let url = run.0 else { return nil }
            return NoteLinkRun(range: run.1, url: url, label: String(text[run.1].characters))
        }
        return nil
    }

    /// Takes the link off the run at the selection; its words stay.
    public static func removingLink(at selection: Range<AttributedString.Index>, in text: AttributedString) -> NoteEdit? {
        guard let found = link(at: selection, in: text) else { return nil }
        var result = text
        let span = NoteFormatter.offsets(of: found.range, in: text)
        result[NoteFormatter.indices(of: span, in: result)].link = nil
        return NoteEdit(text: result, selection: NoteFormatter.indices(of: NoteFormatter.offsets(of: selection, in: text), in: result))
    }

    // MARK: - Typing a link to a note

    /// The `[[query` being typed just before the caret (character offsets): from the `[[` to the
    /// caret, on one line, not yet closed. `nil` when the caret isn't in one.
    public static func typedLinkQuery(in text: String, caret: Int) -> (range: Range<Int>, query: String)? {
        let chars = Array(text)
        guard caret >= 2, caret <= chars.count else { return nil }
        var index = caret - 1
        while index >= 1 {
            let character = chars[index]
            if character == "\n" { return nil }
            if character == "]" && chars[index - 1] == "]" { return nil }
            if character == "[" && chars[index - 1] == "[" {
                let start = index - 1
                let query = String(chars[(index + 1)..<caret])
                return (start..<caret, query)
            }
            index -= 1
        }
        return nil
    }

    /// The text with the typed `[[query` (and a `]]` right after it, if typed) replaced by a
    /// link to the chosen note, labelled with its title.
    public static func completeTypedLink(_ query: Range<Int>, with url: URL, title: String, in text: AttributedString) -> NoteEdit {
        let chars = Array(text.characters)
        let closes = query.upperBound + 1 < chars.count && chars[query.upperBound] == "]" && chars[query.upperBound + 1] == "]"
        let span = query.lowerBound..<(closes ? query.upperBound + 2 : query.upperBound)
        return insertLink(url, label: title, into: text, replacing: NoteFormatter.indices(of: span, in: text))
    }

    // MARK: - Web addresses

    /// A web or mail address typed by the person, or `nil` when it isn't one: http, https and
    /// mailto only; "example.com/page" becomes "https://example.com/page".
    public static func webURL(from typed: String) -> URL? {
        let trimmed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(" ") else { return nil }
        if let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() {
            switch scheme {
            case "http", "https": return url.host?.isEmpty == false ? url : nil
            case "mailto": return trimmed.count > "mailto:".count ? url : nil
            default: break
            }
        }
        // No usable scheme: a bare domain gets https.
        guard trimmed.wholeMatch(of: #/[A-Za-z0-9.-]+\.[A-Za-z]{2,}(/.*)?/#) != nil else { return nil }
        return URL(string: "https://" + trimmed)
    }

    // MARK: - Backlinks

    /// The line of `text` that holds a link to `url`, trimmed to `limit` characters, for the
    /// backlinks list; `nil` when the text has no such link.
    public static func snippet(linkingTo url: URL, in text: AttributedString, limit: Int = 120) -> String? {
        guard let found = text.runs[\.link].first(where: { $0.0 == url }) else { return nil }
        let start = NoteFormatter.offsets(of: found.1, in: text).lowerBound
        guard let line = NoteFormatter.lineOffsets(touching: start..<start, in: text).first else { return nil }
        let words = NoteBodyCodec.plainText(AttributedString(text[NoteFormatter.indices(of: line, in: text)]))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return words.count > limit ? String(words.prefix(limit - 1)) + "…" : words
    }
}

/// Links in Markdown notes: Markdown's own `[label](url)`.
public nonisolated enum MarkdownLinks {

    /// `[label](url)`, with brackets in the label escaped so the link stays one link.
    public static func link(label: String, url: URL) -> String {
        let escaped = label.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "[", with: "\\[")
            .replacingOccurrences(of: "]", with: "\\]")
        return "[\(escaped)](\(url.absoluteString))"
    }

    /// The line of `markdown` that holds `url`, for the backlinks list.
    public static func snippet(linkingTo url: URL, in markdown: String, limit: Int = 120) -> String? {
        guard let line = markdown.components(separatedBy: "\n").first(where: { $0.contains(url.absoluteString) }) else { return nil }
        let words = line.trimmingCharacters(in: .whitespaces)
        return words.count > limit ? String(words.prefix(limit - 1)) + "…" : words
    }
}
