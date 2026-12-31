//
//  HelpButton.swift
//  north_trace
//
//  A toolbar button that opens NorthTrace Help at one page (Phase 10, file 110), for the Dev
//  screens, where Helix 1 had a Dev help button. It's always there, so toolbars stay fixed.
//

import SwiftUI

struct HelpButton: View {
    /// The page's file name without `.md`, for example `dev`.
    let topic: String

    @AppStorage(HelpWindow.topicKey) private var helpTopic: String?
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Help", systemImage: "questionmark.circle") {
            helpTopic = topic
            openWindow(id: SceneID.help)
        }
        .help("Open NorthTrace Help")
    }
}
