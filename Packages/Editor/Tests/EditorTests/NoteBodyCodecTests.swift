import Foundation
import SwiftUI
import Testing
@testable import Editor

struct NoteBodyCodecTests {

    /// A body with every kind of formatting a note can have.
    private func richBody(picture: UUID) -> AttributedString {
        var title = AttributedString("Plan\n")
        title.presentationIntent = PresentationIntent(.header(level: 1), identity: 1)
        var bold = AttributedString("Bold")
        bold.inlinePresentationIntent = .stronglyEmphasized
        var italic = AttributedString(" italic")
        italic.inlinePresentationIntent = .emphasized
        var code = AttributedString(" code")
        code.inlinePresentationIntent = .code
        var link = AttributedString(" Apple")
        link.link = URL(string: "https://apple.com")
        var commented = AttributedString(" noted")
        commented.comment = "Check this"
        var highlighted = AttributedString(" bright")
        highlighted.highlight = "#F5C542"
        var body = title
        for part in [bold, italic, code, link, commented, highlighted] { body += part }
        body += AttributedString("\n")
        body += NoteBodyCodec.pictureAnchor(picture)
        body += AttributedString("\nEnd")
        return body
    }

    @Test func everyAttributeSurvivesARoundTrip() {
        let picture = UUID()
        let original = richBody(picture: picture)
        let stored = NoteBodyCodec.encode(original)
        let decoded = NoteBodyCodec.decode(stored)
        #expect(decoded == original)
        #expect(decoded.runs[\.inlinePresentationIntent].contains { value, _ in value == .stronglyEmphasized })
        #expect(decoded.runs[\.comment].contains { value, _ in value == "Check this" })
        #expect(decoded.runs[\.highlight].contains { value, _ in value == "#F5C542" })
        #expect(NoteBodyCodec.pictureIDs(in: decoded) == [picture])
    }

    /// Awkward text comes back exactly, words and plain text alike (the samples from Helix's
    /// codec tests: empty, emoji and accents, blank lines, tabs, a comment on part of a line).
    @Test(arguments: [
        "",
        "Emoji 🧬🚀 and accents café naïve — “quotes”",
        "Line one\n\nLine three\n",
        "A tab\tthere, [[Wiki Link]] and ☐ ☑ marks",
    ])
    func awkwardTextSurvivesARoundTrip(_ words: String) {
        let original = AttributedString(words)
        let decoded = NoteBodyCodec.decode(NoteBodyCodec.encode(original))
        #expect(decoded == original)
        #expect(NoteBodyCodec.plainText(decoded) == words)
    }

    @Test func aCommentOnPartOfALineStaysOnItsWords() {
        var commented = AttributedString("Commented")
        commented.comment = "a note"
        let original = commented + AttributedString(" words here")
        let decoded = NoteBodyCodec.decode(NoteBodyCodec.encode(original))
        let ranges = decoded.runs[\.comment].compactMap { value, range in value == nil ? nil : range }
        #expect(ranges.count == 1)
        #expect(ranges.first.map { String(decoded[$0].characters) } == "Commented")
    }

    @Test func theStoredFormHasAVersion() {
        let stored = NoteBodyCodec.encode(AttributedString("Hi"))
        #expect(stored.hasPrefix("{"))
        #expect(stored.contains("\"version\":\(NoteBodyCodec.formatVersion)"))
    }

    /// Nothing is lost when a note holds text that isn't an envelope.
    @Test func plainTextReadsAsPlainText() {
        #expect(String(NoteBodyCodec.decode("Just words").characters) == "Just words")
        #expect(NoteBodyCodec.decode("").characters.isEmpty)
        #expect(String(NoteBodyCodec.decode("{not json").characters) == "{not json")
    }

    @Test func storedGivesTheBodyAndItsWords() {
        let body = AttributedString("Before ") + NoteBodyCodec.pictureAnchor(UUID()) + AttributedString(" after")
        let stored = NoteBodyCodec.stored(body)
        #expect(stored.content == NoteBodyCodec.encode(body))
        #expect(stored.plainText == "Before  after")
    }

    @Test func plainTextDropsPictureCharacters() {
        let body = AttributedString("Before ") + NoteBodyCodec.pictureAnchor(UUID()) + AttributedString(" after")
        #expect(NoteBodyCodec.plainText(body) == "Before  after")
    }

    @Test func pictureIDsComeInOrderAndRepeat() {
        let first = UUID(), second = UUID()
        let body = NoteBodyCodec.pictureAnchor(first) + AttributedString("x")
            + NoteBodyCodec.pictureAnchor(second) + AttributedString("y") + NoteBodyCodec.pictureAnchor(first)
        #expect(NoteBodyCodec.pictureIDs(in: body) == [first, second, first])
    }

    @Test func removingAPictureRemovesEveryAnchor() {
        let gone = UUID(), kept = UUID()
        let body = NoteBodyCodec.pictureAnchor(gone) + AttributedString("a")
            + NoteBodyCodec.pictureAnchor(kept) + NoteBodyCodec.pictureAnchor(gone)
        let result = NoteBodyCodec.removingPicture(gone, from: body)
        #expect(NoteBodyCodec.pictureIDs(in: result) == [kept])
        #expect(NoteBodyCodec.plainText(result) == "a")
    }

    /// Attributes outside the note scope (for example a platform font) aren't stored.
    @Test func onlyNoteAttributesAreStored() {
        var text = AttributedString("Styled")
        text.foregroundColor = Color.red
        text.inlinePresentationIntent = .emphasized
        let decoded = NoteBodyCodec.decode(NoteBodyCodec.encode(text))
        #expect(decoded.foregroundColor == nil)
        #expect(decoded.inlinePresentationIntent == .emphasized)
    }

    @Test func pictureAnchorsFollowTheirCopies() {
        let old = UUID(), copy = UUID(), untouched = UUID()
        let body = NoteBodyCodec.pictureAnchor(old) + AttributedString("x") + NoteBodyCodec.pictureAnchor(untouched)
        let moved = NoteBodyCodec.replacingPictureIDs([old: copy], in: body)
        #expect(NoteBodyCodec.pictureIDs(in: moved) == [copy, untouched])
        #expect(NoteBodyCodec.replacingPictureIDs([:], in: body) == body)
    }

    /// A chosen picture goes on its own line, with the caret after it.
    @Test func anInsertedPictureHasItsOwnLine() throws {
        let id = UUID()
        let text = AttributedString("Before")
        let edit = NoteFormatter.insertPicture(id, into: text, replacing: text.endIndex..<text.endIndex)
        #expect(String(edit.text.characters) == "Before\n\u{FFFC}\n")
        #expect(NoteBodyCodec.pictureIDs(in: edit.text) == [id])
        #expect(edit.selection.lowerBound == edit.text.endIndex)

        let empty = AttributedString()
        let first = NoteFormatter.insertPicture(id, into: empty, replacing: empty.startIndex..<empty.endIndex)
        #expect(String(first.text.characters) == "\u{FFFC}\n")
    }
}
