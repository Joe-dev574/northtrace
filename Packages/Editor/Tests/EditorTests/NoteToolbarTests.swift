import Foundation
import SwiftUI
import Testing
@testable import Editor

@MainActor
struct NoteToolbarTests {

    @Test func everyStyleListAndTraitHasItsOwnName() {
        let styles = NoteBlockStyle.menuOrder.map(\.displayName)
        #expect(Set(styles).count == 6 && styles.allSatisfy { !$0.isEmpty })
        let lists = NoteListKind.allCases.map(\.displayName)
        #expect(Set(lists).count == NoteListKind.allCases.count)
        let traits = NoteInlineTrait.allCases.map(\.displayName)
        #expect(Set(traits).count == NoteInlineTrait.allCases.count)
        #expect(Set(NoteInlineTrait.allCases.map(\.systemImage)).count == NoteInlineTrait.allCases.count)
    }

    /// With no editor on screen the toolbar greys out; once one attaches, it asks the editor.
    @Test func theToolbarAsksTheAttachedEditor() {
        let controller = NoteEditorController()
        #expect(!controller.supports(.toggle(.bold)))
        var stored = AttributedString("x")
        let view = NoteTextView(text: Binding(get: { stored }, set: { stored = $0 }), noteID: UUID(), pictures: .none, controller: controller)
        let coordinator = view.makeCoordinator()
        NoteTextView.configure(NoteEditorTextView(usingTextLayoutManager: true), coordinator: coordinator)
        #expect(controller.supports(.toggle(.bold)))
        #expect(controller.supports(.highlight(nil)))
    }
}
