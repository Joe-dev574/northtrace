import Foundation
import Testing
@testable import Editor

struct NoteChecklistTests {

    private func all(_ text: AttributedString) -> Range<AttributedString.Index> { text.startIndex..<text.endIndex }

    private func listed(_ words: String, _ kind: NoteListKind) throws -> AttributedString {
        let text = AttributedString(words)
        return try #require(NoteFormatter.apply(.setList(kind), to: text, selection: all(text))).text
    }

    private func caret(after words: String, in text: AttributedString) throws -> Range<AttributedString.Index> {
        let end = try #require(text.range(of: words)).upperBound
        return end..<end
    }

    private func state(_ text: AttributedString, _ words: String) throws -> NoteFormattingState {
        NoteFormattingState(of: text, selection: try #require(text.range(of: words)))
    }

    // MARK: - Rich-text checklists

    @Test func itemsAreReadWithTheirTicks() throws {
        let text = AttributedString("Intro\n") + (try listed("Call\nWrite", .checklist))
        let ticked = try #require(NoteChecklist.toggling(line: 2, in: text))
        let items = NoteChecklist.items(in: ticked)
        #expect(items.map(\.text) == ["Call", "Write"])
        #expect(items.map(\.line) == [1, 2])
        #expect(items.map(\.isTicked) == [false, true])
    }

    @Test func tickingFlipsOnlyThatItemAndPlainLinesRefuse() throws {
        let text = AttributedString("Intro\n") + (try listed("Call", .checklist))
        let once = try #require(NoteChecklist.toggling(line: 1, in: text))
        #expect(NoteChecklist.items(in: once).first?.isTicked == true)
        let twice = try #require(NoteChecklist.toggling(line: 1, in: once))
        #expect(NoteChecklist.items(in: twice).first?.isTicked == false)
        #expect(NoteChecklist.toggling(line: 0, in: text) == nil)
        #expect(NoteChecklist.toggling(line: 9, in: text) == nil)
    }

    // MARK: - Markdown checklists

    @Test func markdownItemsAreReadAndTicked() throws {
        let markdown = "# Plan\n- [ ] Call\n  - [x] Nested done\n- not a check"
        let items = MarkdownChecklist.items(in: markdown)
        #expect(items.map(\.text) == ["Call", "Nested done"])
        #expect(items.map(\.isTicked) == [false, true])
        let ticked = try #require(MarkdownChecklist.toggling(line: 1, in: markdown))
        #expect(ticked == "# Plan\n- [x] Call\n  - [x] Nested done\n- not a check")
        #expect(MarkdownChecklist.toggling(line: 0, in: markdown) == nil)
    }

    /// Helix's checklist continuation test, for Markdown editors.
    @Test func markdownReturnContinuesOrEndsTheList() {
        #expect(MarkdownChecklist.continuation(after: "- [ ] Write chapter one") == "\n- [ ] ")
        #expect(MarkdownChecklist.continuation(after: "  - [x] Done") == "\n  - [ ] ")
        #expect(MarkdownChecklist.continuation(after: "- [ ] ") == "\n")
        #expect(MarkdownChecklist.continuation(after: "Plain line") == nil)
    }

    // MARK: - Return in a rich-text note

    @Test func returnInAListStartsTheNextItemAndRenumbers() throws {
        let text = try listed("One\nTwo", .numbered)
        let edit = try #require(NoteFormatter.returnKey(in: text, selection: try caret(after: "One", in: text)))
        #expect(String(edit.text.characters) == "One\n\nTwo")
        let ordinals = NoteFormatter.lineOffsets(touching: 0..<edit.text.characters.count, in: edit.text).compactMap { line -> Int? in
            let range = NoteFormatter.indices(of: line, in: edit.text)
            guard case .listItem(let ordinal)? = edit.text[range].runs.first?.presentationIntent?.components.first?.kind else { return nil }
            return ordinal
        }
        #expect(ordinals == [1, 2, 3])
        #expect(try state(edit.text, "Two").list == .numbered)
    }

    @Test func returnInAChecklistStartsAnUntickedItem() throws {
        var text = try listed("Done", .checklist)
        text.checklist = true
        let edit = try #require(NoteFormatter.returnKey(in: text, selection: text.endIndex..<text.endIndex))
        // The new item is the empty last line, so the next typed text carries it.
        #expect(edit.typingParagraph?.checklist == false)
        #expect(NoteFormattingState.listKind(edit.typingParagraph?.intent, checklist: edit.typingParagraph?.checklist) == .checklist)
        #expect(edit.text.runs.first?.checklist == true)
    }

    /// Helix added a line break and left the empty "• " behind.
    @Test func returnOnAnEmptyItemLeavesTheList() throws {
        let text = try listed("Milk\n\n", .bulleted)
        let emptyLine = try #require(text.range(of: "\n\n")).upperBound
        let caretOnEmpty = text.characters.index(before: emptyLine)
        let edit = try #require(NoteFormatter.returnKey(in: text, selection: caretOnEmpty..<caretOnEmpty))
        #expect(String(edit.text.characters) == String(text.characters))
        #expect(try state(edit.text, "Milk").list == .bulleted)
        let lines = NoteFormatter.lineOffsets(touching: 0..<edit.text.characters.count, in: edit.text)
        let second = NoteFormatter.indices(of: lines[1], in: edit.text)
        #expect(edit.text[second].runs.first?.presentationIntent == nil)
    }

    @Test func returnAtTheEndOfAHeadingStartsBody() throws {
        let plain = AttributedString("Title")
        let title = try #require(NoteFormatter.apply(.setBlock(.title), to: plain, selection: all(plain))).text
        let edit = try #require(NoteFormatter.returnKey(in: title, selection: title.endIndex..<title.endIndex))
        #expect(String(edit.text.characters) == "Title\n")
        #expect(edit.typingParagraph == .body)
        #expect(try state(edit.text, "Title").block == .title)
    }

    @Test func returnInPlainTextIsAnOrdinaryLineBreak() throws {
        let text = AttributedString("Plain words")
        #expect(NoteFormatter.returnKey(in: text, selection: try caret(after: "Plain", in: text)) == nil)
    }
}
