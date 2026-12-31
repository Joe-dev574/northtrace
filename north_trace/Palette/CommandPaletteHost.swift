//
//  CommandPaletteHost.swift
//  north_trace
//
//  Phase 7, file 87 (split from Helix 1's CommandPaletteView.swift and its host in
//  ContentView): opening the command palette in a window (View ▸ Go to Anything…, ⌘K) and
//  doing what it chose. Changes from Helix:
//  - The menu item reaches the focused window through a focused value; Helix posted a
//    notification that every window heard.
//  - A chosen action runs after the palette has closed (`onDismiss`), so New Task's sheet can
//    open; Helix deferred with `DispatchQueue.main.async`.
//  - New Note is one undo step through `Note.makeNew`, saved before the window keeps its id;
//    New Folder and New Project open the sidebar's New window (file 81).
//  - New Note, New Task, New Folder and New Project are also offered to the File menu
//    through a focused value (`NewItemActions`, Phase 11), so menu and palette do the same.
//

import Core
import SwiftData
import SwiftUI

extension FocusedValues {
    /// Whether the focused window shows its command palette.
    @Entry var commandPalette: Binding<Bool>?
    /// The focused window's New items, for the File menu (`NewItemCommands`).
    @Entry var newItems: NewItemActions?
}

/// What File ▸ New Note, New Task…, New Folder… and New Project… do in the focused window:
/// the same as the palette's, so there is one way to make each.
struct NewItemActions {
    let newNote: () -> Void
    let newTask: () -> Void
    let newFolder: () -> Void
    let newProject: () -> Void
}

/// View ▸ Go to Anything… (⌘K).
struct CommandPaletteCommands: Commands {
    @FocusedValue(\.commandPalette) private var showsPalette

    var body: some Commands {
        CommandGroup(after: .sidebar) {
            Button("Go to Anything…") { showsPalette?.wrappedValue = true }
                .keyboardShortcut("k", modifiers: .command)
                .disabled(showsPalette == nil)
        }
    }
}

/// Shows a window's palette and carries out what it chose.
struct CommandPaletteHost: ViewModifier {
    @Environment(AppRouter.self) private var router
    @Environment(SidebarState.self) private var sidebar
    @Environment(\.modelContext) private var context
    @State private var showsPalette = false
    @State private var chosen: Palette.Destination?
    @State private var showsNewTask = false

    func body(content: Content) -> some View {
        content
            .focusedSceneValue(\.commandPalette, $showsPalette)
            .focusedSceneValue(\.newItems, NewItemActions(
                newNote: makeNote, newTask: { showsNewTask = true },
                newFolder: { sidebar.newFolder() }, newProject: { sidebar.newProject() }))
            .sheet(isPresented: $showsPalette, onDismiss: carryOut) {
                CommandPalette { chosen = $0 }
            }
            .sheet(isPresented: $showsNewTask) {
                NewTaskSheet(scope: .all) { task in router.open(.task(task.id)) }
            }
    }

    /// Runs once the palette has closed, so a sheet it asks for can open.
    private func carryOut() {
        guard let destination = chosen else { return }
        chosen = nil
        switch destination {
        case .place(let section):
            router.select(section)
        case .item(.project(let id)):
            router.select(.project(id))
        case .item(let target):
            router.open(target)
        case .action(.newNote):
            makeNote()
        case .action(.newTask):
            showsNewTask = true
        case .action(.newFolder):
            sidebar.newFolder()
        case .action(.newProject):
            sidebar.newProject()
        case .action(.todaysNote):
            DailyNoteOpener.open(context: context, router: router)
        }
    }

    /// A new note of the default type, unfiled, as one undo step, opened in this window.
    private func makeNote() {
        let note = UndoStep.perform(String(localized: "New Note"), undoManager: context.undoManager) {
            Note.makeNew(context: context)
        }
        // Saved first, so the note's identity is final before the window keeps it.
        try? context.save()
        router.open(.note(note.id))
    }
}
