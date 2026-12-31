//
//  UndoToolbarButton.swift
//  north_trace
//
//  Ported from Helix 1 (Phase 4, file 39). The toolbar's Undo button, next to Back. It does
//  what ⌘Z does (`AppUndo`, one rule everywhere) and names the step it would undo. Changes
//  from Helix: it reads `AppUndo` instead of keeping its own four notification observers.
//

import SwiftUI

struct UndoToolbarButton: View {
    @Environment(AppUndo.self) private var undo

    var body: some View {
        Button {
            undo.undo()
        } label: {
            Label("Undo", systemImage: "arrow.uturn.backward")
        }
        .disabled(!undo.canUndo)
        .help(undo.undoTitle.map { Text("\($0) (⌘Z)") } ?? Text("Undo (⌘Z)"))
        .accessibilityLabel(undo.undoTitle.map { Text($0) } ?? Text("Undo"))
    }
}
