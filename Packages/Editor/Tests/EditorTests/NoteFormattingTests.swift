import Foundation
import Testing
@testable import Editor

struct NoteFormattingTests {

    // MARK: - Building bodies

    private func styled(_ words: String, _ intent: InlinePresentationIntent? = nil, underline: Bool? = nil, highlight: String? = nil) -> AttributedString {
        var text = AttributedString(words)
        text.inlinePresentationIntent = intent
        text.underline = underline
        text.highlight = highlight
        return text
    }

    /// One list item line, inside a list of `kind`.
    private func listLine(_ words: String, ordered: Bool, ticked: Bool? = nil, identity: Int = 1) -> AttributedString {
        var line = AttributedString(words + "\n")
        let list: PresentationIntent.Kind = ordered ? .orderedList : .unorderedList
        line.presentationIntent = PresentationIntent(.listItem(ordinal: 1), identity: identity + 1,
                                                     parent: PresentationIntent(list, identity: identity))
        line.checklist = ticked
        return line
    }

    private func range(of words: String, in text: AttributedString) throws -> Range<AttributedString.Index> {
        try #require(text.range(of: words))
    }

    private func caret(after words: String, in text: AttributedString) throws -> Range<AttributedString.Index> {
        let end = try range(of: words, in: text).upperBound
        return end..<end
    }

    // MARK: - Character styles

    /// Notes, Pages and TextEdit: a style counts only when all of the selection has it.
    @Test func aMixedSelectionReadsAsOff() throws {
        let text = styled("Bold", .stronglyEmphasized) + styled(" plain")
        let all = text.startIndex..<text.endIndex
        #expect(NoteFormattingState(of: text, selection: all).traits.isEmpty)
        let bold = try range(of: "Bold", in: text)
        #expect(NoteFormattingState(of: text, selection: bold).traits == [.bold])
    }

    @Test func everyTraitIsRead() throws {
        let text = styled("all", [.stronglyEmphasized, .emphasized, .strikethrough, .code], underline: true)
        let state = NoteFormattingState(of: text, selection: text.startIndex..<text.endIndex)
        #expect(state.traits == Set(NoteInlineTrait.allCases))
    }

    /// The caret takes the style of the character before it: what the next keystroke gets.
    @Test func theCaretReadsTheCharacterBeforeIt() throws {
        let text = styled("Bold", .stronglyEmphasized) + styled(" plain")
        #expect(NoteFormattingState(of: text, selection: try caret(after: "Bold", in: text)).traits == [.bold])
        #expect(NoteFormattingState(of: text, selection: try caret(after: " pl", in: text)).traits.isEmpty)
        // At the very start there's nothing before the caret, so the first character counts.
        #expect(NoteFormattingState(of: text, selection: text.startIndex..<text.startIndex).traits == [.bold])
    }

    @Test func emptyTextHasNothingActive() {
        let text = AttributedString()
        #expect(NoteFormattingState(of: text, selection: text.startIndex..<text.endIndex) == NoteFormattingState())
    }

    /// A picture in the selection doesn't make "bold" read as off.
    @Test func picturesDontCountForCharacterStyles() throws {
        let text = styled("Bold ", .stronglyEmphasized) + NoteBodyCodec.pictureAnchor(UUID()) + styled(" more", .stronglyEmphasized)
        #expect(NoteFormattingState(of: text, selection: text.startIndex..<text.endIndex).traits == [.bold])
    }

    // MARK: - Highlights

    @Test func aSharedHighlightIsReadAndAMixedOneIsNot() throws {
        let text = styled("yellow", highlight: "#F5C542") + styled(" green", highlight: "#5BB974")
        #expect(NoteFormattingState(of: text, selection: try range(of: "yellow", in: text)).highlight == "#F5C542")
        #expect(NoteFormattingState(of: text, selection: text.startIndex..<text.endIndex).highlight == nil)
    }

    // MARK: - Paragraph style and lists

    @Test func theBlockStyleIsReadAtTheStartOfTheSelection() throws {
        var title = AttributedString("Plan\n")
        title.presentationIntent = PresentationIntent(.header(level: 1), identity: 1)
        let text = title + AttributedString("Body")
        #expect(NoteFormattingState(of: text, selection: try range(of: "Plan", in: text)).block == .title)
        #expect(NoteFormattingState(of: text, selection: try range(of: "Body", in: text)).block == .body)
    }

    @Test func listKindsComeFromListStructure() throws {
        let bullets = listLine("Milk", ordered: false)
        let numbers = listLine("First", ordered: true, identity: 10)
        let checks = listLine("Call", ordered: false, ticked: false, identity: 20) + listLine("Done", ordered: false, ticked: true, identity: 30)
        let text = bullets + numbers + checks + AttributedString("Plain")
        #expect(NoteFormattingState(of: text, selection: try range(of: "Milk", in: text)).list == .bulleted)
        #expect(NoteFormattingState(of: text, selection: try range(of: "First", in: text)).list == .numbered)
        #expect(NoteFormattingState(of: text, selection: try range(of: "Call", in: text)).list == .checklist)
        #expect(NoteFormattingState(of: text, selection: try range(of: "Done", in: text)).list == .checklist)
        #expect(NoteFormattingState(of: text, selection: try range(of: "Plain", in: text)).list == .none)
    }

    /// "- [ ] " typed as text is just text: lists are structure, never prefixes.
    @Test func typedPrefixesAreNotLists() throws {
        let text = AttributedString("- [ ] not a checklist\n• not a bullet")
        #expect(NoteFormattingState(of: text, selection: try range(of: "not a checklist", in: text)).list == .none)
        #expect(NoteFormattingState(of: text, selection: try range(of: "not a bullet", in: text)).list == .none)
    }

    // MARK: - Stored form

    @Test func underlineListsAndTicksSurviveTheCodec() throws {
        let body = styled("Under", underline: true) + AttributedString("\n")
            + listLine("Call", ordered: false, ticked: false) + listLine("Done", ordered: false, ticked: true, identity: 5)
        let decoded = NoteBodyCodec.decode(NoteBodyCodec.encode(body))
        #expect(decoded == body)
        #expect(decoded[try range(of: "Done", in: decoded)].checklist == true)
        #expect(decoded[try range(of: "Call", in: decoded)].checklist == false)
    }
}
