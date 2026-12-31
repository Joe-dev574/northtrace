//
//  HelpPageReaderScreen.swift
//  north_trace_iOS
//
//  NorthTrace Help on iPhone and iPad (Phase 10c): the contents, and one page. The pages are
//  Core's bundled help (`HelpLibrary.bundled`), the same files as the Mac's Help window, so
//  the two never disagree. Search finds pages from the Search tab.
//

import Core
import Design
import SwiftUI

/// Every help page, in the README table's order.
struct HelpContentsScreen: View {
    var body: some View {
        List(HelpLibrary.bundled.topics) { topic in
            HelpLink(topic: topic)
        }
        .navigationTitle("NorthTrace Help")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct HelpPageReaderScreen: View {
    let topic: HelpTopic

    var body: some View {
        ScrollView {
            MarkdownNoteView(document: topic.document)
                .frame(maxWidth: 720, alignment: .leading)
                .padding(Spacing.md)
                .frame(maxWidth: .infinity)
        }
        .textSelection(.enabled)
        .workspaceSurface(.canvas)
        .navigationTitle(topic.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
