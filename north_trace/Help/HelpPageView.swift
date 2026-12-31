//
//  HelpPageView.swift
//  north_trace
//
//  One page of NorthTrace Help (Phase 10, file 110): Core's `HelpDocument` blocks drawn with
//  the system text styles, so they follow the person's text size. Inline Markdown (bold,
//  code, links) is read by Foundation; a block it can't read is shown as written.
//

import Core
import Design
import SwiftUI

struct HelpPageView: View {
    let topic: HelpTopic

    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    private var theme: WorkspaceTheme { WorkspaceTheme(storedValue: storedTheme) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.md) {
                Text(topic.title)
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(topic.document.blocks.enumerated()), id: \.offset) { _, block in
                    blockView(block)
                }
            }
            .frame(maxWidth: 680, alignment: .leading)
            .padding(Spacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .textSelection(.enabled)
        .tint(theme.tint)
        .workspaceSurface(.detail)
    }

    @ViewBuilder
    private func blockView(_ block: HelpDocument.Block) -> some View {
        switch block {
        case .heading(let level, let text):
            Text(inline(text))
                .font(level == 2 ? .title2.bold() : .headline)
                .padding(.top, level == 2 ? Spacing.sm : 0)
                .accessibilityAddTraits(.isHeader)
        case .paragraph(let text):
            Text(inline(text))
                .fixedSize(horizontal: false, vertical: true)
        case .bullets(let items):
            list(items) { _ in "•" }
        case .numbered(let items):
            list(items) { index in "\(index + 1)." }
        }
    }

    private func list(_ items: [String], marker: @escaping (Int) -> String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Text(verbatim: marker(index))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text(inline(item))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.leading, Spacing.sm)
    }

    /// Bold, code and links from the page's Markdown.
    private func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}
