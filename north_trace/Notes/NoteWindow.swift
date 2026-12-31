//
//  NoteWindow.swift
//  north_trace
//
//  Ported from Helix 1's NoteWindowView.swift (Phase 5, file 69): a note in a window of its
//  own, opened with Open in New Window. Changes from Helix:
//  - The window finds its note by id with a live query, and says so plainly when the note has
//    gone to the Trash or been removed (Helix's "Note Not Found" taught nothing).
//  - It has its own router, as each main window does. A link to another note opens that note in
//    another window here; tasks and plans open in the main window once their screens exist
//    (Phases 6 and 8), so for now their rows in this inspector go nowhere.
//  - The minimum size is the editor's own. Helix fixed 720 × 500 to stop a fresh window
//    collapsing; `defaultSize` on the scene does that now.
//

import Core
import Design
import SwiftData
import SwiftUI

struct NoteWindow: View {
    let noteID: UUID

    @Environment(\.modelContext) private var context
    @Environment(\.openWindow) private var openWindow
    @State private var router = AppRouter()
    @Query private var notes: [Note]

    init(noteID: UUID) {
        self.noteID = noteID
        _notes = Query(filter: #Predicate<Note> { $0.id == noteID && $0.deletedAt == nil })
    }

    var body: some View {
        Group {
            if let note = notes.first {
                NoteEditorScreen(note: note, context: context, device: .thisMac)
            } else {
                ContentUnavailableView(
                    "This note isn't available",
                    systemImage: "note.text",
                    description: Text("It was moved to the Trash or removed. Restore it from the Trash to open it again.")
                )
            }
        }
        .environment(router)
        // A link to another note, clicked here, opens that note in a window of its own.
        .onChange(of: router.detail) { _, target in
            guard case .note(let id) = target, id != noteID else { return }
            openWindow(id: SceneID.note, value: id)
            router.show(nil)
        }
    }
}
