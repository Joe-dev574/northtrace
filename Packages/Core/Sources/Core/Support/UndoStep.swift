//
//  UndoStep.swift
//  Core
//
//  Ported from Helix 1's HelixUndoService.swift and the routing rule in UndoToolbarButton.swift
//  (Phase 4, files 37 and 39). Changes from Helix:
//  - One named step is `UndoStep.perform`, used by every domain write that makes several
//    changes (Helix had the helper, but PlanNextAction and others grouped by hand).
//  - The routing rule ("the focused editor's typing first, then the app's history") is a pure
//    function here, tested without AppKit; the Mac app supplies the focused editor's history.
//  Undo reverts stored state only. Side effects that already happened (a Reminders push, a
//  Spotlight update) aren't replayed in reverse; the next sync puts them right.
//

import Foundation

public enum UndoStep {

    /// Runs `block` as one undo step named `actionName` ("Undo Complete Task"), so every
    /// change inside it undoes with one ⌘Z. With no undo manager (tests, previews) the block
    /// still runs. `block` must be synchronous: changes made after an `await` would fall
    /// outside the step.
    @MainActor @discardableResult
    public static func perform<Result>(
        _ actionName: String, undoManager: UndoManager?, _ block: () throws -> Result
    ) rethrows -> Result {
        guard let undoManager else { return try block() }
        undoManager.beginUndoGrouping()
        defer {
            undoManager.setActionName(actionName)
            undoManager.endUndoGrouping()
        }
        return try block()
    }
}

/// Which history ⌘Z, Edit ▸ Undo and the toolbar's Undo button act on: one rule everywhere.
public enum UndoRoute {

    /// The focused text editor's own history while it has something to undo (the typing in a
    /// note), otherwise the app's history (completing a task, moving a note, Claude's changes).
    @MainActor
    public static func undoTarget(editor: UndoManager?, app: UndoManager?) -> UndoManager? {
        if let editor, editor.canUndo { return editor }
        if let app, app.canUndo { return app }
        return nil
    }

    @MainActor
    public static func redoTarget(editor: UndoManager?, app: UndoManager?) -> UndoManager? {
        if let editor, editor.canRedo { return editor }
        if let app, app.canRedo { return app }
        return nil
    }
}
