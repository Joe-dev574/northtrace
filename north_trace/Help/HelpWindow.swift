//
//  HelpWindow.swift
//  north_trace
//
//  Ported from Helix 1's Views/Sidebar/HelixHelpView.swift (Phase 10, file 110): the
//  NorthTrace Help window (Help ▸ NorthTrace Help, ⌘?), its pages listed on the left and the
//  chosen page on the right, with search. The pages are Core's bundled Markdown help
//  (`HelpLibrary`), so this file holds no help text. Changes from Helix:
//  - Helix wrote every section as SwiftUI views (about 1,300 lines) and searched a keyword
//    list kept by hand. Here each page is its help file, and search reads the pages' words.
//  - A page list beside the page, the Mac's usual help layout, instead of one long scroll with
//    a table of contents at the top. A link to another page opens it here.
//  - Opened from the Help menu. Helix pinned a "Helix Docs" row to the sidebar.
//  Dropped: Helix's sections on Calendar, Focus filters, note templates, Export Everything,
//  "What's new" and Settings ▸ Support, which NorthTrace doesn't have; its "Start here" and
//  "Keyboard shortcuts" became the getting-started and keyboard-shortcuts pages.
//

import Core
import Design
import SwiftUI

struct HelpWindow: View {
    /// The page shown, kept between launches; `HelpButton` sets it to open a page.
    static let topicKey = "helpTopic"

    private let library = HelpLibrary.bundled

    @AppStorage(Self.topicKey) private var selection: String?
    @State private var query = ""

    var body: some View {
        let topics = library.matching(query)
        NavigationSplitView {
            List(topics, selection: $selection) { topic in
                VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                    Text(topic.title)
                    Text(topic.summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .padding(.vertical, Spacing.xs / 2)
                .tag(topic.id)
            }
            .overlay {
                if topics.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 240)
        } detail: {
            if let topic = selection.flatMap(library.topic(id:)) {
                HelpPageView(topic: topic)
                    .id(topic.id)
            } else {
                ContentUnavailableView("Choose a Topic", systemImage: "questionmark.circle",
                                       description: Text("Pick a topic on the left, or search for a word."))
            }
        }
        .searchable(text: $query, placement: .sidebar, prompt: "Search Help")
        // Typing a search opens the best match, so the page follows the list.
        .onChange(of: query) {
            if let first = topics.first, !topics.contains(where: { $0.id == selection }) {
                selection = first.id
            }
        }
        .onAppear {
            if selection == nil { selection = library.topics.first?.id }
        }
        // A link to another page (`[Tasks](tasks.md)`) opens it here; other links open as usual.
        .environment(\.openURL, OpenURLAction { url in
            guard let topic = library.topic(forLink: url.relativeString) else { return .systemAction }
            query = ""
            selection = topic.id
            return .handled
        })
        .frame(minWidth: 640, idealWidth: 820, minHeight: 480, idealHeight: 640)
        .navigationTitle("NorthTrace Help")
    }
}
