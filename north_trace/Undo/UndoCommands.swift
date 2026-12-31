//
//  UndoCommands.swift
//  north_trace
//
//  Phase 4: Edit ▸ Undo / Redo (⌘Z / ⌘⇧Z) through `AppUndo`, so the menu, the keys and the
//  toolbar button follow one rule: the focused editor's typing first, then the app's history.
//  (Helix did this inside HelixCommands; the rest of the menu commands arrive with file 46.)
//

import SwiftUI

struct UndoCommands: Commands {
    let undo: AppUndo

    var body: some Commands {
        CommandGroup(replacing: .undoRedo) {
            Button(undo.undoTitle ?? String(localized: "Undo")) { undo.undo() }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!undo.canUndo)
            Button(undo.redoTitle ?? String(localized: "Redo")) { undo.redo() }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!undo.canRedo)
        }
    }
}
