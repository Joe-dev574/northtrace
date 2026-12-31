import Foundation
import SwiftData
import Testing
@testable import Core

struct UndoStepTests {

    @Test func severalChangesUndoAsOneNamedStep() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let undo = UndoManager()
        context.undoManager = undo
        let task = UserTask(title: "Call")
        context.insert(task)
        try context.save()
        undo.removeAllActions()

        UndoStep.perform("Complete Task", undoManager: undo) {
            task.complete()
            task.isFlagged = true
        }
        context.processPendingChanges()
        #expect(undo.undoActionName == "Complete Task")
        undo.undo()
        context.processPendingChanges()
        #expect(!task.isCompleted)
        #expect(!task.isFlagged)
        #expect(!undo.canUndo)
    }

    @Test func withoutAnUndoManagerTheChangeStillHappens() {
        let task = UserTask(title: "Call")
        let result = UndoStep.perform("Complete Task", undoManager: nil) { () -> Bool in
            task.complete()
            return task.isCompleted
        }
        #expect(result)
    }

    /// One rule for ⌘Z: the editor's typing first, then the app's history.
    @Test func theFocusedEditorComesFirst() {
        let editor = UndoManager(), app = UndoManager()
        editor.groupsByEvent = false
        app.groupsByEvent = false
        #expect(UndoRoute.undoTarget(editor: editor, app: app) == nil)

        register(on: app)
        #expect(UndoRoute.undoTarget(editor: editor, app: app) === app)   // editor has nothing to undo
        #expect(UndoRoute.undoTarget(editor: nil, app: app) === app)

        register(on: editor)
        #expect(UndoRoute.undoTarget(editor: editor, app: app) === editor)

        editor.undo()
        #expect(UndoRoute.redoTarget(editor: editor, app: app) === editor)
        #expect(UndoRoute.undoTarget(editor: editor, app: app) === app)
    }

    private final class Box { var value = 0 }
    /// An undo manager doesn't keep its targets alive, so the test does.
    private let box = Box()

    private func register(on manager: UndoManager) {
        manager.beginUndoGrouping()
        Self.registerToggle(on: manager, target: box)
        manager.endUndoGrouping()
    }

    /// Like a real change: undoing it registers the redo.
    private static func registerToggle(on manager: UndoManager, target: Box) {
        manager.registerUndo(withTarget: target) { box in registerToggle(on: manager, target: box) }
    }
}
