//
//  NewItemCommands.swift
//  north_trace
//
//  File ▸ New Note (⌘N), New Task… (⇧⌘T), New Folder… (⇧⌘N), New Project… (⌃⌘P) and New
//  Window (⌥⌘N) (Phase 11, journal #503). Folder and Project moved here from the sidebar's
//  toolbar menu, where their shortcuts didn't fire until the menu had been opened.
//  Helix had ⌘N for New Note and took ⌘T for New Task, which removed Format ▸ Show Fonts;
//  NorthTrace keeps ⌘T for Show Fonts and gives New Task ⇧⌘T, beside the other New
//  shortcuts (⇧⌘N folder, ⇧⌘P plan, ⇧⌘D decision, ⇧⌘I issue, ⇧⌘R release). New Window moves to
//  ⌥⌘N, as in Mail. The commands act on the focused window through `NewItemActions`, the
//  palette's own New Note and New Task.
//

import SwiftUI

struct NewItemCommands: Commands {
    @FocusedValue(\.newItems) private var newItems
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Note") { newItems?.newNote() }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(newItems == nil)
            Button("New Task…") { newItems?.newTask() }
                .keyboardShortcut("t", modifiers: [.command, .shift])
                .disabled(newItems == nil)
            Button("New Folder…") { newItems?.newFolder() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(newItems == nil)
            Button("New Project…") { newItems?.newProject() }
                .keyboardShortcut("p", modifiers: [.control, .command])
                .disabled(newItems == nil)
            Divider()
            Button("New Window") { openWindow(id: SceneID.main) }
                .keyboardShortcut("n", modifiers: [.command, .option])
        }
    }
}
