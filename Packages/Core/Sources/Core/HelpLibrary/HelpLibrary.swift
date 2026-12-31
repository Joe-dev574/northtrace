//
//  HelpLibrary.swift
//  Core
//
//  The in-app help's pages, in order, with search (Phase 10, file 110). The pages are the
//  Markdown files in Core's `Help/` folder (the help drafts, which lived in docs/help until
//  now), bundled with Core so the Mac's Help window and, later, the iPhone's reader (10c)
//  show the same words. The order and each page's one-line summary come from the table in
//  `Help/README.md`, which also holds the writing rules; tests keep the table and the files
//  in step. Changes from Helix 1's HelixHelpView:
//  - Search looks in each page's words as well as its title and summary, ignoring capitals and
//    accents. Helix searched a hand-kept keyword list per section, which went stale.
//  - A link between pages (`[Tasks](tasks.md)`) is a real link the screen can follow.
//

import Foundation

public nonisolated struct HelpTopic: Identifiable, Hashable, Sendable {
    /// The file's name without `.md`, for example `notes`.
    public let id: String
    public let summary: String
    public let document: HelpDocument

    public var title: String { document.title.isEmpty ? id : document.title }

    public static func == (a: HelpTopic, b: HelpTopic) -> Bool { a.id == b.id }
    public func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

public nonisolated struct HelpLibrary: Sendable {
    /// The README's file: the writing rules and the table of pages, never a page itself.
    public static let indexFile = "README.md"

    public let topics: [HelpTopic]

    /// The help bundled with Core; empty if the folder is missing (which tests catch).
    public static let bundled: HelpLibrary = {
        guard let folder = bundledFolder else { return HelpLibrary(topics: []) }
        return HelpLibrary(folder: folder)
    }()

    /// Core's copy of the `Help` folder. Built from the bundle's resource folder:
    /// `url(forResource:withExtension:)` doesn't find a copied folder.
    static var bundledFolder: URL? {
        guard let folder = Bundle.module.resourceURL?.appending(path: "Help", directoryHint: .isDirectory),
              FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) else { return nil }
        return folder
    }

    public init(topics: [HelpTopic]) {
        self.topics = topics
    }

    /// Reads the pages listed in `folder`'s README table, in its order. A listed file that's
    /// missing is skipped.
    public init(folder: URL) {
        let index = (try? String(contentsOf: folder.appending(path: Self.indexFile), encoding: .utf8)) ?? ""
        topics = Self.indexRows(in: index).compactMap { row in
            guard let markdown = try? String(contentsOf: folder.appending(path: row.file), encoding: .utf8) else {
                return nil
            }
            return HelpTopic(id: String(row.file.dropLast(3)), summary: row.summary,
                             document: HelpDocument(markdown: markdown))
        }
    }

    public func topic(id: String) -> HelpTopic? {
        topics.first { $0.id == id }
    }

    /// The page a link points at: `notes.md`, `notes.md#pictures` or `notes`. `nil` for links
    /// that leave the help (web addresses, `northtrace://` links).
    public func topic(forLink link: String) -> HelpTopic? {
        guard !link.contains(":") else { return nil }
        let file = link.split(separator: "#", maxSplits: 1).first.map(String.init) ?? link
        return topic(id: file.hasSuffix(".md") ? String(file.dropLast(3)) : file)
    }

    /// Pages containing every word of `query` (in any order, ignoring capitals and accents),
    /// those with a word in the title first, otherwise in the help's order. Every page for an
    /// empty query.
    public func matching(_ query: String) -> [HelpTopic] {
        let words = Self.fold(query).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return topics }
        let found = topics.filter { topic in
            let text = Self.fold(topic.title + "\n" + topic.summary + "\n" + topic.document.plainText)
            return words.allSatisfy { text.contains($0) }
        }
        let inTitle = found.filter { topic in words.contains { Self.fold(topic.title).contains($0) } }
        return inTitle + found.filter { !inTitle.contains($0) }
    }

    // MARK: - Reading

    /// `(file, summary)` for each `| [name](file.md) | summary |` row of the README's table.
    static func indexRows(in markdown: String) -> [(file: String, summary: String)] {
        markdown.components(separatedBy: .newlines).compactMap { line in
            let cells = line.split(separator: "|", omittingEmptySubsequences: true)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard cells.count >= 2,
                  let open = cells[0].firstIndex(of: "("), let close = cells[0].lastIndex(of: ")"),
                  open < close else { return nil }
            let file = String(cells[0][cells[0].index(after: open)..<close])
            guard file.hasSuffix(".md"), !file.contains("/") else { return nil }
            return (file, cells[1])
        }
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
