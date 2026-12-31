//
//  MarkdownNoteView.swift
//  north_trace_iOS
//
//  A Markdown note or help page drawn read-only on iPhone and iPad (Phase 10c): headings, paragraphs and
//  lists from Core's `HelpDocument` reader (the one the help uses), with bold, italic, code and
//  links styled by Foundation, and checklist lines (`- [ ]`, `- [x]`) shown as boxes. Anything
//  the reader doesn't know, like a pipe table, is shown as written, so nothing is hidden.
//

import Core
import Design
import SwiftUI

struct MarkdownNoteView: View {
    let document: HelpDocument

    init(markdown: String) {
        document = HelpDocument(markdown: markdown)
    }

    /// A help page, or other Markdown already read.
    init(document: HelpDocument) {
        self.document = document
    }

    var body: some View {
        // A Markdown note's first `#` line is part of its text, so it's shown as a heading.
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if !document.title.isEmpty {
                Text(inline(document.title))
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
            }
            ForEach(Array(document.blocks.enumerated()), id: \.offset) { _, block in
                view(for: block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func view(for block: HelpDocument.Block) -> some View {
        switch block {
        case .heading(let level, let text):
            Text(inline(text))
                .font(level == 2 ? .title3.bold() : .headline)
                .padding(.top, Spacing.xs)
                .accessibilityAddTraits(.isHeader)
        case .paragraph(let text):
            Text(inline(text))
                .fixedSize(horizontal: false, vertical: true)
        case .bullets(let items):
            VStack(alignment: .leading, spacing: Spacing.xs) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    let check = ChecklistLine(item)
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        Image(systemName: check.symbol)
                            .imageScale(check.isChecklist ? .medium : .small)
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text(inline(check.text))
                            .strikethrough(check.isDone)
                            .foregroundStyle(check.isDone ? .secondary : .primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(check.accessibilityValue)
                }
            }
        case .numbered(let items):
            VStack(alignment: .leading, spacing: Spacing.xs) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        Text(verbatim: "\(index + 1).")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        Text(inline(item))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}

/// A list line that may be a checklist item: `[ ] Buy milk` or `[x] Buy milk`.
private struct ChecklistLine {
    let text: String
    let isChecklist: Bool
    let isDone: Bool

    init(_ line: String) {
        let lowered = line.prefix(4).lowercased()
        if lowered == "[ ] " {
            (text, isChecklist, isDone) = (String(line.dropFirst(4)), true, false)
        } else if lowered == "[x] " {
            (text, isChecklist, isDone) = (String(line.dropFirst(4)), true, true)
        } else {
            (text, isChecklist, isDone) = (line, false, false)
        }
    }

    var symbol: String {
        isChecklist ? (isDone ? "checkmark.square" : "square") : "circle.fill"
    }

    var accessibilityValue: Text {
        guard isChecklist else { return Text(verbatim: "") }
        return isDone ? Text("Done") : Text("Not done")
    }
}
