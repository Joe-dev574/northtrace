//
//  HelpDocument.swift
//  Core
//
//  One page of the in-app help (Phase 10, file 110), read from its Markdown file in `Help/`.
//  Replaces the help Helix 1 wrote as SwiftUI views (Views/Sidebar/HelixHelpView.swift, about
//  1,300 lines of text in code): the pages are now the plain-words Markdown files written
//  as each part of the app was built, so the help and the drafts can't drift apart.
//
//  It reads only what the help pages use: `#` headings, paragraphs, `-` bullet lists and
//  `1.` numbered lists (continuation lines indented), with inline Markdown (bold, code,
//  links) left in each block's text for the screen to style. Anything else reads as a
//  paragraph, so nothing is ever lost.
//

import Foundation

public nonisolated struct HelpDocument: Equatable, Sendable {
    public enum Block: Equatable, Sendable {
        /// `##` is level 2, `###` level 3. The page's `#` title is `title`, not a block.
        case heading(level: Int, text: String)
        case paragraph(String)
        case bullets([String])
        case numbered([String])
    }

    /// The first `#` heading, or "" if the page has none.
    public let title: String
    public let blocks: [Block]

    public init(markdown: String) {
        var parser = Parser()
        for line in markdown.components(separatedBy: .newlines) {
            parser.read(line)
        }
        parser.finishBlock()
        title = parser.title
        blocks = parser.blocks
    }

    /// The page's words without Markdown marks, for search.
    public var plainText: String {
        var parts = [title]
        for block in blocks {
            switch block {
            case .heading(_, let text), .paragraph(let text): parts.append(text)
            case .bullets(let items), .numbered(let items): parts.append(contentsOf: items)
            }
        }
        return parts.joined(separator: "\n")
            .replacing("**", with: "")
            .replacing("`", with: "")
    }

    private struct Parser {
        var title = ""
        var blocks: [Block] = []
        private var paragraph: [String] = []
        private var items: [String] = []
        private var listIsNumbered = false

        mutating func read(_ rawLine: String) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                finishBlock()
            } else if let (level, text) = heading(line) {
                finishBlock()
                if level == 1, title.isEmpty { title = text } else { blocks.append(.heading(level: max(level, 2), text: text)) }
            } else if let text = bullet(line) {
                startItem(text, numbered: false)
            } else if let text = numberedItem(line) {
                startItem(text, numbered: true)
            } else if !items.isEmpty, rawLine.hasPrefix(" ") {
                // An indented line carries on the list item above it.
                items[items.count - 1] += " " + line
            } else {
                finishList()
                paragraph.append(line)
            }
        }

        mutating func finishBlock() {
            if !paragraph.isEmpty {
                blocks.append(.paragraph(paragraph.joined(separator: " ")))
                paragraph = []
            }
            finishList()
        }

        private mutating func startItem(_ text: String, numbered: Bool) {
            if !items.isEmpty, numbered != listIsNumbered { finishList() }
            if !paragraph.isEmpty { finishBlock() }
            listIsNumbered = numbered
            items.append(text)
        }

        private mutating func finishList() {
            guard !items.isEmpty else { return }
            blocks.append(listIsNumbered ? .numbered(items) : .bullets(items))
            items = []
        }

        private func heading(_ line: String) -> (Int, String)? {
            let hashes = line.prefix { $0 == "#" }.count
            guard (1...3).contains(hashes), line.dropFirst(hashes).first == " " else { return nil }
            return (hashes, line.dropFirst(hashes + 1).trimmingCharacters(in: .whitespaces))
        }

        private func bullet(_ line: String) -> String? {
            guard line.hasPrefix("- ") || line.hasPrefix("* ") else { return nil }
            return String(line.dropFirst(2))
        }

        private func numberedItem(_ line: String) -> String? {
            let digits = line.prefix(while: \.isNumber)
            guard !digits.isEmpty, line.dropFirst(digits.count).hasPrefix(". ") else { return nil }
            return String(line.dropFirst(digits.count + 2))
        }
    }
}
