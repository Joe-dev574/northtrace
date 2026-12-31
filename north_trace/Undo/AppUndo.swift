//
//  AppUndo.swift
//  north_trace
//
//  Ported from Helix 1's HelixUndoBridge.swift and HelixUndoRouter (Phase 4, files 38–39).
//  Owns the one app-wide undo history, installed on the store's main context, and says what
//  Edit ▸ Undo / Redo, ⌘Z and the toolbar's Undo button would do right now. They all ask
//  `UndoRoute` (Core): the focused editor's typing first, then the app's history.
//  Changes from Helix:
//  - `@Observable`, no Combine (Helix published an `epoch` counter to force redraws).
//  - One set of observers for the whole app; Helix's toolbar button kept four more of its own.
//  - It re-checks after every event (`NSApplication.didUpdateNotification`), so the Edit menu
//    follows focus moving out of a note too. Helix only re-checked on undo changes and window
//    focus, so the menu could still offer the note's "Undo Typing" after clicking away.
//  - Menu titles come from the system's localized `undoMenuItemTitle`.
//  Never observe `.NSUndoManagerCheckpoint`: reading `canUndo` posts one, so it would loop.
//

import AppKit
import Core
import Observation

@MainActor @Observable
final class AppUndo {

    /// The app's history: every change made through Core's functions lands here.
    @ObservationIgnored let manager: UndoManager

    /// What Undo and Redo would do right now; nil when there's nothing to do.
    private(set) var undoTitle: String?
    private(set) var redoTitle: String?

    var canUndo: Bool { undoTitle != nil }
    var canRedo: Bool { redoTitle != nil }

    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init(levelsOfUndo: Int = 20) {
        let manager = UndoManager()
        manager.levelsOfUndo = levelsOfUndo
        manager.groupsByEvent = true
        self.manager = manager
        watch()
    }

    func undo() {
        UndoRoute.undoTarget(editor: focusedEditorHistory, app: manager)?.undo()
        refresh()
    }

    func redo() {
        UndoRoute.redoTarget(editor: focusedEditorHistory, app: manager)?.redo()
        refresh()
    }

    /// The focused text editor's own history (a note's typing), if any. `NSApp` is nil until
    /// AppKit has started, and `AppUndo` is made before that (in the app's `init`), so it's
    /// read as an optional: reading it directly crashed the app at launch.
    private var focusedEditorHistory: UndoManager? {
        ((NSApp as NSApplication?)?.keyWindow?.firstResponder as? NSTextView)?.undoManager
    }

    private func refresh() {
        let undo = UndoRoute.undoTarget(editor: focusedEditorHistory, app: manager)?.undoMenuItemTitle
        let redo = UndoRoute.redoTarget(editor: focusedEditorHistory, app: manager)?.redoMenuItemTitle
        // Only assign real changes, so views that read these redraw only when needed.
        if undo != undoTitle { undoTitle = undo }
        if redo != redoTitle { redoTitle = redo }
    }

    private func watch() {
        let names: [Notification.Name] = [
            .NSUndoManagerDidCloseUndoGroup,
            .NSUndoManagerDidUndoChange,
            .NSUndoManagerDidRedoChange,
            NSApplication.didUpdateNotification,
        ]
        // Any undo manager, not just ours: the editor's typing decides what Undo does too.
        observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
        // No refresh here: nothing can be undone yet, and AppKit hasn't started.
    }
}
