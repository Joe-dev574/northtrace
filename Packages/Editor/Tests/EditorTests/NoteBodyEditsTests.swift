import Foundation
import Testing
@testable import Editor

struct NoteBodyEditsTests {

    @Test func appendingKeepsPicturesAndFormattingAndAddsBodyLines() {
        let picture = UUID()
        var heading = AttributedString("Plan\n")
        heading.presentationIntent = PresentationIntent(.header(level: 1), identity: 1)
        var bold = AttributedString("Bold")
        bold.inlinePresentationIntent = .stronglyEmphasized
        let body = heading + bold + AttributedString("\n") + NoteBodyCodec.pictureAnchor(picture) + AttributedString("\n\n")
        let result = NoteBodyEdits.appending("Next step\nThen ship", to: NoteBodyCodec.encode(body))
        let decoded = NoteBodyCodec.decode(result.content)
        #expect(NoteBodyCodec.pictureIDs(in: decoded) == [picture])
        #expect(result.plainText == "Plan\nBold\n\nNext step\nThen ship")
        #expect(NoteBodyEdits.formatting(in: result.content) == [.headings, .bold])
        let added = decoded.runs.last
        #expect(added?.presentationIntent == nil)
        #expect(added?.inlinePresentationIntent == nil)
    }

    @Test func appendingToEmptyOrPlainTextBodies() {
        #expect(NoteBodyEdits.appending("Hello", to: "").plainText == "Hello")
        // A body that isn't an envelope (written by Core as plain words) reads as plain text.
        #expect(NoteBodyEdits.appending("Two", to: "One\n").plainText == "One\nTwo")
    }

    @Test func lastListItemKeepsItsListWhenTextIsAdded() {
        var item = AttributedString("Milk")
        let list = PresentationIntent(.unorderedList, identity: 1)
        item.presentationIntent = PresentationIntent(.listItem(ordinal: 1), identity: 2, parent: list)
        item.checklist = false
        let result = NoteBodyEdits.appending("After", to: NoteBodyCodec.encode(item))
        let decoded = NoteBodyCodec.decode(result.content)
        // The newline joins the item's own run: it ends that line.
        let newline = decoded.range(of: "\n").flatMap { decoded[$0].runs.first }
        #expect(newline?.checklist == false)
        #expect(newline?.presentationIntent == item.presentationIntent)
        #expect(decoded.runs.last?.presentationIntent == nil)
    }

    @Test func formattingIsReadFromMeaningAndIgnoresBlankRuns() {
        #expect(NoteBodyEdits.formatting(in: NoteBodyEdits.plain("Just words\nMore").content).isEmpty)
        var blank = AttributedString("   ")
        blank.inlinePresentationIntent = .stronglyEmphasized
        #expect(NoteBodyEdits.formatting(in: NoteBodyCodec.encode(AttributedString("A") + blank)).isEmpty)

        var link = AttributedString("Apple")
        link.link = URL(string: "https://apple.com")
        var highlight = AttributedString(" bright")
        highlight.highlight = "#F5C542"
        var quote = AttributedString(" quoted")
        quote.presentationIntent = PresentationIntent(.paragraph, identity: 1, parent: PresentationIntent(.blockQuote, identity: 2))
        var tick = AttributedString(" task")
        tick.checklist = true
        tick.presentationIntent = PresentationIntent(.listItem(ordinal: 1), identity: 4,
                                                     parent: PresentationIntent(.unorderedList, identity: 3))
        let found = NoteBodyEdits.formatting(in: NoteBodyCodec.encode(link + highlight + quote + tick))
        #expect(found == [.checklists, .quotes, .links, .highlights])
    }

    @Test func plainTextWithPicturesPutsEachOnItsOwnLine() {
        let first = UUID(), second = UUID()
        let made = NoteBodyEdits.plain("Shelf idea\nFrom the shop", pictures: [first, second])
        let body = NoteBodyCodec.decode(made.content)
        #expect(NoteBodyCodec.pictureIDs(in: body) == [first, second])
        #expect(made.plainText.hasPrefix("Shelf idea\nFrom the shop"))
        #expect(NoteBodyEdits.pictureCount(in: made.content) == 2)

        let onlyPictures = NoteBodyEdits.plain("", pictures: [first])
        #expect(NoteBodyCodec.pictureIDs(in: NoteBodyCodec.decode(onlyPictures.content)) == [first])
        #expect(!String(NoteBodyCodec.decode(onlyPictures.content).characters).hasPrefix("\n"))
    }

    @Test func picturesAreCounted() {
        let body = NoteBodyCodec.pictureAnchor(UUID()) + AttributedString("x") + NoteBodyCodec.pictureAnchor(UUID())
        #expect(NoteBodyEdits.pictureCount(in: NoteBodyCodec.encode(body)) == 2)
        #expect(NoteBodyEdits.pictureCount(in: "plain") == 0)
    }

    @Test func formattingRawValuesAreStable() {
        // Not stored, but the connector words them by case; keep the list in this order.
        #expect(NoteBodyEdits.Formatting.allCases.map(\.rawValue) == [
            "headings", "lists", "checklists", "quotes", "codeBlocks", "bold", "italic", "code",
            "strikethrough", "underline", "links", "highlights", "comments",
        ])
    }
}
