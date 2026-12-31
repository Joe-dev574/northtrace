#if os(macOS)
import AppKit
import Foundation
import Observation
import SwiftUI
import Testing
@testable import Editor

/// The Mac Markdown editor, driven through its coordinator with a real NSTextView.
@MainActor
struct MarkdownTextViewTests {

    private final class Harness {
        var stored: String
        var opened: [URL] = []
        let textView = NSTextView(usingTextLayoutManager: true)
        var coordinator: MarkdownTextView.Coordinator!

        init(_ text: String, suggestions: [NoteLinkSuggestion] = []) {
            stored = text
            let view = MarkdownTextView(
                text: Binding(get: { self.stored }, set: { self.stored = $0 }),
                openLink: { url in self.opened.append(url); return true },
                suggestNotes: { query in suggestions.filter { $0.title.localizedStandardContains(query) || query.isEmpty } })
            coordinator = view.makeCoordinator()
            MarkdownTextView.configure(textView, coordinator: coordinator)
            coordinator.load(text, into: textView)
        }

        func type(_ text: String) {
            textView.insertText(text, replacementRange: textView.selectedRange())
        }

        func caretAtEnd() {
            textView.setSelectedRange(NSRange(location: (textView.string as NSString).length, length: 0))
        }
    }

    @Test func typingReachesTheBindingAndIsStyled() throws {
        let harness = Harness("# Plan\n")
        harness.caretAtEnd()
        harness.type("Some **bold** words")
        #expect(harness.stored == "# Plan\nSome **bold** words")
        let storage = try #require(harness.textView.textStorage)
        let bold = (storage.string as NSString).range(of: "bold")
        let font = try #require(storage.attribute(.font, at: bold.location, effectiveRange: nil) as? NSFont)
        #expect(font.fontDescriptor.symbolicTraits.contains(.bold))
        let title = try #require(storage.attribute(.font, at: 2, effectiveRange: nil) as? NSFont)
        #expect(title.pointSize > MarkdownTextView.bodyFont.pointSize)       // the heading is bigger
    }

    @Test func returnInAListCarriesItOnAsOneUndoStep() {
        let harness = Harness("- Milk")
        harness.caretAtEnd()
        #expect(harness.coordinator.textView(harness.textView, doCommandBy: #selector(NSResponder.insertNewline(_:))))
        #expect(harness.stored == "- Milk\n- ")
        harness.coordinator.undoHistory.undo()
        #expect(harness.stored == "- Milk")
    }

    @Test func undoingTypingReachesTheBinding() {
        let harness = Harness("Plan")
        harness.caretAtEnd()
        harness.type("!")
        #expect(harness.stored == "Plan!")
        harness.coordinator.undoHistory.undo()
        #expect(harness.textView.string == "Plan")
        #expect(harness.stored == "Plan")
        harness.coordinator.undoHistory.redo()
        #expect(harness.stored == "Plan!")
    }

    /// Helix wrote [[Title]] and found the note by its title.
    @Test func doubleBracketsOfferNotesAndReturnLinksOneByID() throws {
        let plan = NoteLinkSuggestion(id: UUID(), title: "Plan", detail: "",
                                      url: try #require(URL(string: "northtrace://note/ABC")))
        let harness = Harness("See ", suggestions: [plan])
        harness.caretAtEnd()
        harness.type("[[Pl")
        #expect(harness.coordinator.textView(harness.textView, doCommandBy: #selector(NSResponder.insertNewline(_:))))
        #expect(harness.stored == "See [Plan](northtrace://note/ABC)")
    }

    /// Markdown notes share the rich editor's toolbar (file 72).
    @Test func theToolbarDrivesTheMarkdownEditorAsOneUndoStep() {
        let controller = NoteEditorController()
        var stored = "Make this bold"
        let textView = NSTextView(usingTextLayoutManager: true)
        let view = MarkdownTextView(text: Binding(get: { stored }, set: { stored = $0 }), controller: controller)
        let coordinator = view.makeCoordinator()
        MarkdownTextView.configure(textView, coordinator: coordinator)
        coordinator.load(stored, into: textView)
        textView.setSelectedRange((textView.string as NSString).range(of: "this"))

        #expect(!controller.supports(.toggle(.underline)))       // greyed out, not removed
        #expect(controller.perform(.toggle(.bold)))
        #expect(stored == "Make **this** bold")
        #expect(controller.formatting.traits == [.bold])
        #expect(coordinator.undoHistory.undoActionName == "Bold")
        coordinator.undoHistory.undo()
        #expect(stored == "Make this bold")
    }

    @Test func northTraceLinksOpenHereAndWebLinksInTheBrowser() throws {
        let harness = Harness("x")
        let note = try #require(URL(string: "northtrace://note/ABC"))
        #expect(harness.coordinator.textView(harness.textView, clickedOnLink: note, at: 0))
        #expect(harness.opened == [note])
        #expect(!harness.coordinator.textView(harness.textView, clickedOnLink: try #require(URL(string: "https://apple.com")), at: 0))
    }

    @Test func textFromElsewhereClearsTheUndoHistory() {
        let harness = Harness("First")
        harness.caretAtEnd()
        harness.type("!")
        #expect(harness.coordinator.undoHistory.canUndo)
        harness.coordinator.load("Another item", into: harness.textView)
        #expect(!harness.coordinator.undoHistory.canUndo)
        #expect(harness.textView.string == "Another item")
    }
}

/// Ported from Helix's MarkdownEditorBindingTests (issue 495CFC70): one editor reused for
/// another item must type into the item on screen.
@Suite("Markdown editor follows the item on screen")
@MainActor
struct MarkdownEditorBindingTests {

    @Observable
    final class TwoItems {
        var showB = false
        var a = "Issue A notes"
        var b = "Issue B notes"
    }

    struct Harness: View {
        @Bindable var model: TwoItems
        var body: some View {
            MarkdownTextView(text: model.showB ? $model.b : $model.a)
                .frame(width: 400, height: 300)
        }
    }

    private func textView(in view: NSView) -> NSTextView? {
        if let found = view as? NSTextView { return found }
        for subview in view.subviews {
            if let found = textView(in: subview) { return found }
        }
        return nil
    }

    /// Lets SwiftUI's queued updates run.
    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(200))
    }

    @Test("Typing after switching items edits the item on screen, not the previous one")
    func typingGoesToCurrentItem() async throws {
        let model = TwoItems()
        let host = NSHostingView(rootView: Harness(model: model))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        try await settle()
        let textView = try #require(textView(in: host))
        #expect(textView.string == "Issue A notes")

        model.showB = true
        host.layoutSubtreeIfNeeded()
        try await settle()
        #expect(textView.string == "Issue B notes")

        textView.setSelectedRange(NSRange(location: (textView.string as NSString).length, length: 0))
        textView.insertText("!", replacementRange: NSRange(location: NSNotFound, length: 0))
        host.layoutSubtreeIfNeeded()
        try await settle()

        #expect(model.b == "Issue B notes!")
        #expect(model.a == "Issue A notes")
        #expect(textView.string == "Issue B notes!")
        window.contentView = nil
    }
}
#endif
