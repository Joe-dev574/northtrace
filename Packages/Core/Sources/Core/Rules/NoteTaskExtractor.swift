//
//  NoteTaskExtractor.swift
//  Core
//
//  Ported from Helix 1's Services/NoteTaskExtractor.swift (Phase 6, file 78): finds task-shaped
//  lines in a note and proposes them; the person reviews them before anything is made
//  (NoteTaskReviewSheet in the Mac app). Nothing here makes tasks or talks to Reminders.
//
//  A line proposes a task when it's
//    - a line with a `>` date marker:   `>tomorrow 9am prep for standup`, `email Sam >Friday`
//    - an unticked checklist item:      (with or without a marker)
//  A `>` counts only when text follows it directly, so a Markdown quote (`> text`) never does,
//  and not inside `code` or a ``` fence. Ticked items are skipped.
//
//  Changes from Helix:
//  - It reads lines that already know whether they're checklist items (`Line.checklist`), so
//    rich-text notes, whose checklists are list structure (decision 4954DC32), and Markdown
//    notes share it. Helix looked for "- [ ]" typed into the text, which NorthTrace's rich text
//    no longer holds.
//  - Dates come from `DueDateParser` (file 73): no time named means the end of the working day.
//    Helix's comment still listed an ISO "legacy syntax"; there's no such form.
//  - Titles already made into tasks from this note are left out here (`excluding`), so the rule
//    is tested; Helix filtered them in the editor view.
//

import Foundation

public nonisolated enum NoteTaskExtractor {

    /// One line of a note, as the editor reads it.
    public struct Line: Equatable, Sendable {
        public var text: String
        /// `nil` for an ordinary line; otherwise whether the checklist item is ticked. `text`
        /// is then the item's words, without any "- [ ]".
        public var checklist: Bool?

        public init(_ text: String, checklist: Bool? = nil) {
            self.text = text
            self.checklist = checklist
        }
    }

    /// One task-shaped line.
    public struct Proposal: Identifiable, Hashable, Sendable {
        /// The comparable title (`key(for:)`): stable while other lines change.
        public let id: String
        /// The line it came from, counting from 0.
        public let line: Int
        public let title: String
        public let dueDate: Date?
        public let isChecklistItem: Bool
    }

    /// Every proposal in `lines`, in order. A title seen before (in `lines`, or in `excluding`,
    /// the titles of tasks already made from the note) is left out.
    public static func proposals(in lines: [Line], excluding existingTitles: [String] = [],
                                 calendar: Calendar = .current) -> [Proposal] {
        var seen = Set(existingTitles.map(key(for:)))
        var results: [Proposal] = []
        var inFence = false
        for (number, line) in lines.enumerated() {
            // Lines inside ``` fences are examples, not tasks.
            if line.checklist == nil, line.text.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                inFence.toggle()
                continue
            }
            guard !inFence, let proposal = proposal(from: line, number: number, calendar: calendar),
                  seen.insert(proposal.id).inserted else { continue }
            results.append(proposal)
        }
        return results
    }

    /// The form titles are compared in: lowercased, spaces collapsed.
    public static func key(for title: String) -> String {
        title.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    // MARK: - One line

    private static func proposal(from line: Line, number: Int, calendar: Calendar) -> Proposal? {
        if line.checklist == true { return nil }
        let isChecklistItem = line.checklist == false
        var text = line.text.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }

        var dueDate: Date?
        if let marker = markerIndex(in: text) {
            let before = String(text[..<marker])
            let after = String(text[text.index(after: marker)...])
            if let match = DueDateParser.firstMatch(in: after, calendar: calendar),
               after[after.startIndex..<match.range.lowerBound].allSatisfy(\.isWhitespace) {
                // The date sits right after the marker; what follows it joins the words before.
                dueDate = match.date
                text = [before, String(after[match.range.upperBound...])]
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                    .joined(separator: " ")
            } else if !isChecklistItem {
                return nil // a `>` without a date after it (`a>b`) isn't a task
            }
        } else if !isChecklistItem {
            return nil
        }

        let title = withoutListMarker(text)
            .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters.subtracting(["?", "!"])))
        guard !title.isEmpty else { return nil }
        return Proposal(id: key(for: title), line: number, title: title, dueDate: dueDate, isChecklistItem: isChecklistItem)
    }

    /// The first `>` followed directly by a character that isn't a space, outside `code`.
    private static func markerIndex(in text: String) -> String.Index? {
        var inCode = false
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.index(after: index)
            if text[index] == "`" {
                inCode.toggle()
            } else if text[index] == ">", !inCode, next < text.endIndex, !text[next].isWhitespace {
                return index
            }
            index = next
        }
        return nil
    }

    /// Drops a Markdown list marker (`- `, `* `, `+ `, `1. `) at the start.
    private static func withoutListMarker(_ text: String) -> String {
        guard let range = text.range(of: #"^\s*([-*+]|\d+\.)\s+"#, options: .regularExpression) else { return text }
        return String(text[range.upperBound...])
    }
}
