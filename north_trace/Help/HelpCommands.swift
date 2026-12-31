//
//  HelpCommands.swift
//  north_trace
//
//  The Help menu (Phase 10, files 109 and 110): NorthTrace Help (⌘?), which opens the help
//  window, and Welcome to NorthTrace, which reopens the tour. It replaces the system's own
//  "NorthTrace Help" item, which would look for a help book NorthTrace doesn't have.
//

import SwiftUI

struct HelpCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .help) {
            Button("NorthTrace Help") { openWindow(id: SceneID.help) }
                .keyboardShortcut("?", modifiers: .command)
            Button("Welcome to NorthTrace") { openWindow(id: SceneID.welcome) }
        }
    }
}
