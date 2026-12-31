import Foundation
import Testing
@testable import Editor

struct NoteLinksTests {

    private let noteLink = URL(string: "northtrace://note/7C9E6679-7425-40DE-944B-E07FC1F90AE7")!

    @Test func aLinkReplacesTheSelectionAndStopsAtItsWords() throws {
        let text = AttributedString("See plan here")
        let plan = try #require(text.range(of: "plan"))
        let edit = NoteLinks.insertLink(noteLink, label: "Launch plan", into: text, replacing: plan)
        #expect(String(edit.text.characters) == "See Launch plan here")
        let launch = try #require(edit.text.range(of: "Launch"))
        let found = try #require(NoteLinks.link(at: launch, in: edit.text))
        #expect(found.url == noteLink)
        #expect(found.label == "Launch plan")
        // The caret ends after the link, and the words after it aren't linked.
        #expect(edit.selection.isEmpty)
        let after = try #require(edit.text.range(of: " here"))
        #expect(edit.text[after].link == nil)
    }

    @Test func aBlankLabelKeepsTheSelectedWords() throws {
        let text = AttributedString("Read this")
        let words = try #require(text.range(of: "this"))
        let edit = NoteLinks.insertLink(noteLink, label: "  ", into: text, replacing: words)
        #expect(String(edit.text.characters) == "Read this")
        let linked = try #require(edit.text.range(of: "this"))
        #expect(NoteLinks.link(at: linked, in: edit.text)?.url == noteLink)
    }

    /// A typed `[[title]]` becomes the chosen note's link.
    @Test func aTypedLinkBecomesALinkByID() throws {
        let text = AttributedString("Ask about [[Launch]] soon")
        let typed = try #require(MarkdownPatterns.typedLinks(in: String(text.characters)).first)
        let chars = String(text.characters)
        let start = chars.distance(from: chars.startIndex, to: typed.range.lowerBound)
        let length = chars.distance(from: typed.range.lowerBound, to: typed.range.upperBound)
        let range = NoteFormatter.indices(of: start..<(start + length), in: text)
        let edit = NoteLinks.insertLink(noteLink, label: typed.title, into: text, replacing: range)
        #expect(String(edit.text.characters) == "Ask about Launch soon")
        let launch = try #require(edit.text.range(of: "Launch"))
        #expect(NoteLinks.link(at: launch, in: edit.text)?.url == noteLink)
    }

    @Test func removingALinkKeepsItsWords() throws {
        let text = NoteLinks.insertLink(noteLink, label: "Plan", into: AttributedString("x "),
                                        replacing: AttributedString("x ").endIndex..<AttributedString("x ").endIndex).text
        let caret = text.endIndex..<text.endIndex
        let edit = try #require(NoteLinks.removingLink(at: caret, in: text))
        #expect(String(edit.text.characters) == "x Plan")
        #expect(edit.text.runs.allSatisfy { $0.link == nil })
        #expect(NoteLinks.removingLink(at: caret, in: edit.text) == nil)
    }

    @Test func onlyWebAndMailAddressesAreAccepted() {
        #expect(NoteLinks.webURL(from: "https://apple.com/notes")?.absoluteString == "https://apple.com/notes")
        #expect(NoteLinks.webURL(from: "  apple.com/notes ")?.absoluteString == "https://apple.com/notes")
        #expect(NoteLinks.webURL(from: "mailto:joe@example.com") != nil)
        #expect(NoteLinks.webURL(from: "javascript:alert(1)") == nil)
        #expect(NoteLinks.webURL(from: "file:///etc/passwd") == nil)
        #expect(NoteLinks.webURL(from: "https://") == nil)
        #expect(NoteLinks.webURL(from: "not a link") == nil)
        #expect(NoteLinks.webURL(from: "plain") == nil)
    }

    // MARK: - Backlinks

    @Test func theSnippetIsTheLineHoldingTheLink() throws {
        let base = AttributedString("First line\nCall about ")
        let linked = NoteLinks.insertLink(noteLink, label: "the plan", into: base, replacing: base.endIndex..<base.endIndex).text
        let text = linked + AttributedString(" today\nLast line")
        #expect(NoteLinks.snippet(linkingTo: noteLink, in: text) == "Call about the plan today")
        #expect(NoteLinks.snippet(linkingTo: URL(string: "https://apple.com")!, in: text) == nil)
        let long = NoteLinks.snippet(linkingTo: noteLink, in: text, limit: 10)
        #expect(long == "Call abou…")
    }

    /// Core finds backlinks by looking for the link in the stored body, so it must be there as written.
    @Test func theStoredBodyHoldsTheLinkAsWritten() {
        let text = NoteLinks.insertLink(noteLink, label: "Plan", into: AttributedString(),
                                        replacing: AttributedString().startIndex..<AttributedString().endIndex).text
        #expect(NoteBodyCodec.encode(text).contains(noteLink.absoluteString))
    }

    @Test func markdownLinksEscapeTheirLabel() {
        #expect(MarkdownLinks.link(label: "Plan [v2]", url: noteLink) == "[Plan \\[v2\\]](\(noteLink.absoluteString))")
        let markdown = "# Notes\nSee [Plan](\(noteLink.absoluteString)) now"
        #expect(MarkdownLinks.snippet(linkingTo: noteLink, in: markdown) == "See [Plan](\(noteLink.absoluteString)) now")
    }

    // MARK: - Typing [[

    @Test func theQueryIsWhatsTypedAfterTheBrackets() throws {
        let text = "See [[Lau"
        let found = try #require(NoteLinks.typedLinkQuery(in: text, caret: text.count))
        #expect(found.query == "Lau")
        #expect(found.range == 4..<9)
        #expect(NoteLinks.typedLinkQuery(in: "See [[", caret: 6)?.query == "")
    }

    @Test func noQueryAcrossLinesAfterAClosedLinkOrWithoutBrackets() {
        #expect(NoteLinks.typedLinkQuery(in: "[[Half\nway", caret: 10) == nil)
        #expect(NoteLinks.typedLinkQuery(in: "[[Done]] and", caret: 12) == nil)
        #expect(NoteLinks.typedLinkQuery(in: "Plain [x", caret: 8) == nil)
        #expect(NoteLinks.typedLinkQuery(in: "", caret: 0) == nil)
    }

    @Test func choosingANoteReplacesTheTypedLink() throws {
        let typed = AttributedString("See [[Lau]] soon")
        let query = try #require(NoteLinks.typedLinkQuery(in: "See [[Lau", caret: 9))
        let edit = NoteLinks.completeTypedLink(query.range, with: noteLink, title: "Launch", in: typed)
        #expect(String(edit.text.characters) == "See Launch soon")
        let launch = try #require(edit.text.range(of: "Launch"))
        #expect(edit.text[launch].link == noteLink)

        let open = AttributedString("See [[Lau")
        let unclosed = NoteLinks.completeTypedLink(query.range, with: noteLink, title: "Launch", in: open)
        #expect(String(unclosed.text.characters) == "See Launch")
    }
}
