import Foundation
import Testing
@testable import Editor

struct MarkdownFormatterTests {

    private func run(_ command: NoteFormatCommand, _ text: String, _ selected: String? = nil, caret: Int? = nil) throws -> MarkdownEdit {
        let range = selected.map { (text as NSString).range(of: $0) } ?? NSRange(location: caret ?? (text as NSString).length, length: 0)
        return try #require(MarkdownFormatter.apply(command, to: text, selection: range, now: Date(timeIntervalSince1970: 0)))
    }

    @Test func boldWrapsAndUnwrapsFromEitherSide() throws {
        let on = try run(.toggle(.bold), "Make this bold", "this")
        #expect(on.text == "Make **this** bold")
        #expect((on.text as NSString).substring(with: on.selection) == "this")
        // Pressing it again with the words still selected takes the marks off.
        let off = try #require(MarkdownFormatter.apply(.toggle(.bold), to: on.text, selection: on.selection))
        #expect(off.text == "Make this bold")
        // With the marks selected too.
        #expect(try run(.toggle(.bold), "Make **this** bold", "**this**").text == "Make this bold")
    }

    @Test func italicDoesntTakeBoldsMarks() throws {
        #expect(try run(.toggle(.italic), "Make **this** bold", "this").text == "Make ***this*** bold")
    }

    @Test func withNothingSelectedAPairWaitsForTheWords() throws {
        let edit = try run(.toggle(.strikethrough), "Done ", caret: 5)
        #expect(edit.text == "Done ~~~~")
        #expect(edit.selection == NSRange(location: 7, length: 0))
    }

    @Test func codeOverSeveralLinesBecomesABlock() throws {
        #expect(try run(.toggle(.code), "let a\nlet b", "let a\nlet b").text == "```\nlet a\nlet b\n```")
    }

    @Test func paragraphStylesReplaceTheLinesMark() throws {
        #expect(try run(.setBlock(.heading), "# Plan", caret: 3).text == "## Plan")
        #expect(try run(.setBlock(.body), "- Plan", caret: 3).text == "Plan")
        #expect(try run(.setBlock(.quote), "Plan", caret: 0).text == "> Plan")
    }

    @Test func listsNumberUpAndToggleOff() throws {
        let numbered = try run(.setList(.numbered), "Milk\nBread\n\nEggs", "Milk\nBread\n\nEggs")
        #expect(numbered.text == "1. Milk\n2. Bread\n\n3. Eggs")
        let off = try #require(MarkdownFormatter.apply(.setList(.numbered), to: numbered.text, selection: numbered.selection))
        #expect(off.text == "Milk\nBread\n\nEggs")
        #expect(try run(.setList(.checklist), "- Milk", caret: 3).text == "- [ ] Milk")   // bullet → checklist
    }

    @Test func linksAndTablesAreInserted() throws {
        let link = try run(.insertLink, "See Apple", "Apple")
        #expect(link.text == "See [Apple](https://)")
        #expect((link.text as NSString).substring(with: link.selection) == "https://")
        #expect(try run(.insertNoteLink, "See ", caret: 4).text == "See [[")
        let table = try run(.insertTable(rows: 1, columns: 2), "Notes", caret: 5)
        #expect(table.text == "Notes\n|     |     |\n| --- | --- |\n|     |     |\n")
    }

    @Test func whatMarkdownCantHoldIsUnsupported() {
        #expect(!MarkdownFormatter.supports(.toggle(.underline)))
        #expect(!MarkdownFormatter.supports(.highlight("#3B82F6")))
        #expect(!MarkdownFormatter.supports(.comment))
        #expect(MarkdownFormatter.supports(.insertTable(rows: 2, columns: 3)))
        #expect(MarkdownFormatter.apply(.comment, to: "x", selection: NSRange(location: 0, length: 1)) == nil)
    }

    @Test func theStateReadsTheMarksAtTheCaret() {
        let text = "## Plan\n- **Milk** and more"
        let inBold = MarkdownFormatter.state(of: text, selection: NSRange(location: 13, length: 0))
        #expect(inBold.traits == [.bold])
        #expect(inBold.list == .bulleted)
        #expect(MarkdownFormatter.state(of: text, selection: NSRange(location: 4, length: 0)).block == .heading)
    }
}
