#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import Editor

/// NSTextView doesn't call `textDidChange` for Undo and Redo of typing; the stored body must
/// follow them anyway, or the note keeps the undone words (found porting file 71).
@MainActor
struct NoteTextViewUndoTests {

    @Test func undoAndRedoOfTypingReachTheStoredBody() async throws {
        var stored = AttributedString("Plan")
        let textView = NoteEditorTextView(usingTextLayoutManager: true)
        let view = NoteTextView(text: Binding(get: { stored }, set: { stored = $0 }), noteID: UUID(), pictures: .none)
        let coordinator = view.makeCoordinator()
        NoteTextView.configure(textView, coordinator: coordinator)
        coordinator.load(stored, noteID: view.noteID, into: textView)
        textView.setSelectedRange(NSRange(location: 4, length: 0))
        textView.insertText("!", replacementRange: textView.selectedRange())
        #expect(String(stored.characters) == "Plan!")

        coordinator.undoHistory.undo()
        #expect(textView.string == "Plan")
        // The read-back runs once the undo's edit is over.
        for _ in 0..<20 where String(stored.characters) != "Plan" { try await Task.sleep(for: .milliseconds(10)) }
        #expect(String(stored.characters) == "Plan")

        coordinator.undoHistory.redo()
        for _ in 0..<20 where String(stored.characters) != "Plan!" { try await Task.sleep(for: .milliseconds(10)) }
        #expect(String(stored.characters) == "Plan!")
    }
}
#endif
