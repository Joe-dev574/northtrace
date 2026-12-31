import Testing
@testable import Editor

struct MarkdownPatternsTests {

    /// Helix's wikilink test: titles come out in order.
    @Test func typedLinksComeOutInOrder() {
        let text = "See [[Daily Plan]] and [[Project X]] today."
        #expect(MarkdownPatterns.typedLinks(in: text).map(\.title) == ["Daily Plan", "Project X"])
    }

    @Test func theRangeCoversTheBrackets() throws {
        let text = "Go to [[Plan]] now"
        let link = try #require(MarkdownPatterns.typedLinks(in: text).first)
        #expect(text[link.range] == "[[Plan]]")
    }

    @Test func titlesAreTrimmedAndBlankOnesAreSkipped() {
        let text = "[[  Roadmap  ]] [[   ]] [[]]"
        #expect(MarkdownPatterns.typedLinks(in: text).map(\.title) == ["Roadmap"])
    }

    /// Helix's pattern matched across a line break; a link stays on one line.
    @Test func aLinkNeverSpansLines() {
        #expect(MarkdownPatterns.typedLinks(in: "[[Half\nway]]").isEmpty)
    }

    @Test func extraBracketsDontSwallowTheTitle() {
        #expect(MarkdownPatterns.typedLinks(in: "[[[Plan]]]").map(\.title) == ["Plan"])
        #expect(MarkdownPatterns.typedLinks(in: "a [single] link and [[Real]]").map(\.title) == ["Real"])
    }
}
