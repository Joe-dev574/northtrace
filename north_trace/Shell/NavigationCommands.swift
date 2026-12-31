//
//  NavigationCommands.swift
//  north_trace
//
//  Ported from Helix 1's HelixCommands.swift (Phase 4, file 46; Undo and Redo are in
//  UndoCommands). Menu commands that move the focused window: they act on its `AppRouter`
//  directly (focused scene value), not through notifications. Changes from Helix:
//  - Search is ⌥⌘F, as in Apple Notes. Helix took ⌘F for app-wide Search, which left a note's
//    own Find (⌘F) unreachable from the keyboard.
//  - Back has a menu item and ⌘[.
//  - Capture (⌘⇧N) arrives with its screen (Phase 10b); the command palette (⌘K) is
//    `CommandPaletteCommands` (file 87);
//    the Dev shortcuts (⌘⇧P, ⌘⇧D, ⌘⇧I, ⌘⇧R, ⌃⌘P) with the Dev screens (Phase 8).
//

import Core
import SwiftUI

struct NavigationCommands: Commands {
    @FocusedValue(AppRouter.self) private var router

    var body: some Commands {
        CommandGroup(after: .sidebar) {
            Button("Back") { router?.goBack() }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(router?.canGoBack != true)
            Button("Search Everything") { router?.select(.search) }
                .keyboardShortcut("f", modifiers: [.command, .option])
                .disabled(router == nil)
        }
    }
}
