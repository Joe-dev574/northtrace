import Foundation
import Testing
@testable import Editor

struct MarkdownStyleTests {

    private func kinds(_ markdown: String) -> [(String, MarkdownStyleSpan.Kind)] {
        let text = markdown as NSString
        return MarkdownStyle.spans(in: markdown).map { (text.substring(with: $0.range), $0.kind) }
    }

    @Test func headingsSeparateTheirMarksFromTheirWords() {
        let spans = kinds("## Launch plan")
        #expect(spans.contains { $0.0 == "## " && $0.1 == .mark })
        #expect(spans.contains { $0.0 == "Launch plan" && $0.1 == .heading(level: 2) })
    }

    @Test func boldAndItalicDontOverlap() {
        let spans = kinds("Some **bold** and *slanted* words")
        #expect(spans.contains { $0.0 == "bold" && $0.1 == .bold })
        #expect(spans.contains { $0.0 == "slanted" && $0.1 == .italic })
        #expect(!spans.contains { $0.1 == .italic && $0.0.contains("bold") })
        #expect(spans.filter { $0.1 == .mark }.map(\.0) == ["**", "**", "*", "*"])
    }

    @Test func linksKeepTheirAddress() throws {
        let spans = kinds("See [Plan](northtrace://note/ABC) now")
        let link = try #require(spans.first { if case .link = $0.1 { true } else { false } })
        #expect(link.0 == "Plan")
        #expect(link.1 == .link(try #require(URL(string: "northtrace://note/ABC"))))
        #expect(spans.contains { $0.0 == "](northtrace://note/ABC)" && $0.1 == .mark })
    }

    @Test func tickedChecklistItemsAreDone() {
        let spans = kinds("- [x] Milk\n- [ ] Bread")
        #expect(spans.contains { $0.0 == "- [x] " && $0.1 == .mark })
        #expect(spans.contains { $0.0 == "Milk" && $0.1 == .done })
        #expect(!spans.contains { $0.0 == "Bread" && $0.1 == .done })
    }

    @Test func codeIsStyledAsCode() {
        let spans = kinds("Run `swift test` then\n```\nlet a = **b**\n```")
        #expect(spans.contains { $0.0 == "`swift test`" && $0.1 == .code })
        #expect(spans.contains { $0.0.hasPrefix("```") && $0.1 == .code })
    }

    @Test func emptyTextHasNothingToStyle() {
        #expect(MarkdownStyle.spans(in: "").isEmpty)
    }
}

struct MarkdownEditingTests {

    @Test func returnCarriesAListOn() throws {
        let bullets = try #require(MarkdownEditing.returnKey(in: "- Milk", caret: 6))
        #expect(bullets.text == "- Milk\n- ")
        #expect(bullets.caret == 9)
        let numbers = try #require(MarkdownEditing.returnKey(in: "  3. Pack", caret: 9))
        #expect(numbers.text == "  3. Pack\n  4. ")
        let checklist = try #require(MarkdownEditing.returnKey(in: "- [x] Done", caret: 10))
        #expect(checklist.text == "- [x] Done\n- [ ] ")       // a new item starts unticked
    }

    @Test func returnOnAnEmptyItemEndsTheList() throws {
        let ended = try #require(MarkdownEditing.returnKey(in: "- Milk\n- ", caret: 9))
        #expect(ended.text == "- Milk\n")
        #expect(ended.caret == 7)
    }

    @Test func returnElsewhereIsAPlainLineBreak() {
        #expect(MarkdownEditing.returnKey(in: "Just words", caret: 10) == nil)
        #expect(MarkdownEditing.returnKey(in: "- Milk", caret: 1) == nil)   // inside the mark
    }

    /// Helix wrote [[Title]] and found the note by its title; the link is by id now.
    @Test func aChosenSuggestionBecomesALinkByID() throws {
        let url = try #require(URL(string: "northtrace://note/ABC"))
        let text = "See [[Pla]] soon"
        let query = try #require(NoteLinks.typedLinkQuery(in: text, caret: 9))
        let done = MarkdownEditing.completeTypedLink(query.range, with: url, title: "Plan", in: text)
        #expect(done.text == "See [Plan](northtrace://note/ABC) soon")
        #expect(done.caret == "See [Plan](northtrace://note/ABC)".count)
    }
}
