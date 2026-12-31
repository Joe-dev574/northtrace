#if os(macOS)
import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Editor

/// The Mac editor, driven through its coordinator with a real NSTextView.
@MainActor
struct NoteTextViewTests {

    /// A text view wired to a coordinator, with the body kept in `stored`.
    private final class Harness {
        var stored: AttributedString
        var opened: [URL] = []
        let controller = NoteEditorController()
        let textView = NoteEditorTextView(usingTextLayoutManager: true)
        var coordinator: NoteTextView.Coordinator!

        init(_ text: AttributedString, suggestions: [NoteLinkSuggestion] = []) {
            stored = text
            let view = NoteTextView(
                text: Binding(get: { self.stored }, set: { self.stored = $0 }),
                noteID: UUID(), pictures: .none, controller: controller,
                openLink: { url in self.opened.append(url); return true },
                suggestNotes: { query in suggestions.filter { $0.title.localizedStandardContains(query) || query.isEmpty } })
            coordinator = view.makeCoordinator()
            NoteTextView.configure(textView, coordinator: coordinator)
            coordinator.load(text, noteID: view.noteID, into: textView)
        }

        func select(_ words: String) {
            let range = (textView.string as NSString).range(of: words)
            textView.setSelectedRange(range)
        }
    }

    @Test func aCommandChangesTheStoredBodyAsOneUndoStep() throws {
        let harness = Harness(AttributedString("Make this bold"))
        harness.select("this")
        #expect(harness.controller.perform(.toggle(.bold)))
        let bold = try #require(harness.stored.range(of: "this"))
        #expect(harness.stored[bold].inlinePresentationIntent == .stronglyEmphasized)
        #expect(harness.controller.formatting.traits == [.bold])
        #expect(harness.coordinator.undoHistory.undoActionName == "Bold")

        harness.coordinator.undoHistory.undo()
        #expect(harness.stored.runs.allSatisfy { $0.inlinePresentationIntent == nil })
        #expect(harness.coordinator.undoHistory.redoActionName == "Bold")
        harness.coordinator.undoHistory.redo()
        let again = try #require(harness.stored.range(of: "this"))
        #expect(harness.stored[again].inlinePresentationIntent == .stronglyEmphasized)
    }

    /// Typing `[[` offers notes; Return chooses the highlighted one and links it by id.
    @Test func typingDoubleBracketsOffersNotesAndReturnLinksOne() throws {
        let launch = NoteLinkSuggestion(id: UUID(), title: "Launch", detail: "Work",
                                        url: try #require(URL(string: "northtrace://note/7C9E6679-7425-40DE-944B-E07FC1F90AE7")))
        let harness = Harness(AttributedString("See "), suggestions: [launch])
        harness.textView.setSelectedRange(NSRange(location: 4, length: 0))
        #expect(harness.controller.perform(.insertNoteLink))   // types "[["
        harness.textView.insertText("La", replacementRange: harness.textView.selectedRange())
        #expect(harness.coordinator.suggestions?.notes == [launch])

        #expect(harness.coordinator.handleSuggestionCommand(#selector(NSResponder.insertNewline(_:))))
        #expect(String(harness.stored.characters) == "See Launch")
        let linked = try #require(harness.stored.range(of: "Launch"))
        #expect(harness.stored[linked].link == launch.url)
        #expect(harness.coordinator.suggestions == nil)
    }

    @Test func escapeClosesTheSuggestionsAndOtherKeysPassThrough() throws {
        let note = NoteLinkSuggestion(id: UUID(), title: "Plan", detail: "", url: try #require(URL(string: "northtrace://note/7C9E6679-7425-40DE-944B-E07FC1F90AE7")))
        let harness = Harness(AttributedString("[["), suggestions: [note])
        harness.textView.setSelectedRange(NSRange(location: 2, length: 0))
        harness.textView.insertText("P", replacementRange: harness.textView.selectedRange())
        #expect(!harness.coordinator.handleSuggestionCommand(#selector(NSResponder.deleteBackward(_:))))
        #expect(harness.coordinator.handleSuggestionCommand(#selector(NSResponder.cancelOperation(_:))))
        #expect(harness.coordinator.suggestions == nil)
        #expect(!harness.coordinator.handleSuggestionCommand(#selector(NSResponder.insertNewline(_:))))
    }

    @Test func theMenuOffersEditingACommentOverOne() throws {
        var noted = AttributedString("Noted")
        noted.comment = "Why?"
        let harness = Harness(noted + AttributedString(" plain"))
        let onComment = NSMenu()
        harness.coordinator.addEditorItems(to: onComment, at: 1)
        #expect(onComment.items.contains { $0.title == "Edit Comment…" })
        #expect(onComment.items.contains { $0.title == "Remove Comment" })
        let elsewhere = NSMenu()
        harness.coordinator.addEditorItems(to: elsewhere, at: 8)
        #expect(elsewhere.items.contains { $0.title == "Add Comment…" })
        #expect(elsewhere.items.contains { $0.title == "Paragraph Style" })
    }

    @Test func linksAndCommentsComeThroughTheController() throws {
        let harness = Harness(AttributedString("See the plan"))
        harness.select("plan")
        let link = try #require(URL(string: "northtrace://note/7C9E6679-7425-40DE-944B-E07FC1F90AE7"))
        harness.controller.insertLink(link, label: "")
        let linked = try #require(harness.stored.range(of: "plan"))
        #expect(harness.stored[linked].link == link)

        harness.select("See")
        harness.controller.addComment("Who?")
        let noted = try #require(harness.stored.range(of: "See"))
        #expect(harness.stored[noted].comment == "Who?")
    }

    @Test func returnInAListStartsTheNextItem() throws {
        let plain = AttributedString("Milk")
        let list = try #require(NoteFormatter.apply(.setList(.bulleted), to: plain, selection: plain.startIndex..<plain.endIndex)).text
        let harness = Harness(list)
        harness.textView.setSelectedRange(NSRange(location: 4, length: 0))
        #expect(harness.coordinator.textView(harness.textView, doCommandBy: #selector(NSResponder.insertNewline(_:))))
        #expect(harness.textView.string == "Milk\n")
        // The new item has no characters yet: what's typed next joins the same list, numbered.
        harness.textView.insertText("Eggs", replacementRange: harness.textView.selectedRange())
        let eggs = try #require(harness.stored.range(of: "Eggs"))
        #expect(NoteFormattingState(of: harness.stored, selection: eggs).list == .bulleted)
        guard case .listItem(let ordinal)? = harness.stored[eggs].presentationIntent?.components.first?.kind else {
            Issue.record("Eggs isn't a list item"); return
        }
        #expect(ordinal == 2)
    }

    @Test func returnInPlainTextIsLeftToTheTextView() {
        let harness = Harness(AttributedString("Plain"))
        harness.textView.setSelectedRange(NSRange(location: 5, length: 0))
        #expect(!harness.coordinator.textView(harness.textView, doCommandBy: #selector(NSResponder.insertNewline(_:))))
    }

    @Test func northTraceLinksOpenThroughTheRouterAndWebLinksDont() throws {
        let harness = Harness(AttributedString("x"))
        let note = try #require(URL(string: "northtrace://note/7C9E6679-7425-40DE-944B-E07FC1F90AE7"))
        #expect(harness.coordinator.textView(harness.textView, clickedOnLink: note, at: 0))
        #expect(harness.opened == [note])
        #expect(!harness.coordinator.textView(harness.textView, clickedOnLink: URL(string: "https://apple.com")!, at: 0))
    }

    /// As in Notes, an empty note starts in the Title style.
    @Test func anEmptyNoteStartsAsATitle() throws {
        let harness = Harness(AttributedString())
        let font = try #require(harness.textView.typingAttributes[.font] as? NSFont)
        #expect(font.pointSize == NSFont.preferredFont(forTextStyle: .title1).pointSize)
    }

    /// A caret toggle shows as active until the caret moves.
    @Test func aCaretToggleShowsUntilTheCaretMoves() {
        let harness = Harness(AttributedString("Plain words"))
        harness.textView.setSelectedRange(NSRange(location: 5, length: 0))
        #expect(harness.controller.perform(.toggle(.italic)))
        #expect(harness.controller.formatting.traits == [.italic])
        harness.textView.setSelectedRange(NSRange(location: 2, length: 0))
        #expect(harness.controller.formatting.traits.isEmpty)
    }
}
#endif
