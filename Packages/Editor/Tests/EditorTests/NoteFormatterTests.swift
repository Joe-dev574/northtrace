import Foundation
import Testing
@testable import Editor

struct NoteFormatterTests {

    private func all(_ text: AttributedString) -> Range<AttributedString.Index> { text.startIndex..<text.endIndex }

    private func range(of words: String, in text: AttributedString) throws -> Range<AttributedString.Index> {
        try #require(text.range(of: words))
    }

    private func state(_ text: AttributedString, _ words: String) throws -> NoteFormattingState {
        NoteFormattingState(of: text, selection: try range(of: words, in: text))
    }

    // MARK: - Character styles

    /// Helix flipped each run, so a half-bold selection swapped its bold and plain parts.
    @Test func aMixedSelectionBecomesAllBoldThenAllPlain() throws {
        var bold = AttributedString("Half")
        bold.inlinePresentationIntent = .stronglyEmphasized
        let text = bold + AttributedString(" plain")
        let once = try #require(NoteFormatter.apply(.toggle(.bold), to: text, selection: all(text)))
        #expect(NoteFormattingState(of: once.text, selection: all(once.text)).traits == [.bold])
        let twice = try #require(NoteFormatter.apply(.toggle(.bold), to: once.text, selection: once.selection))
        #expect(NoteFormattingState(of: twice.text, selection: all(twice.text)).traits.isEmpty)
        #expect(twice.text.runs.allSatisfy { $0.inlinePresentationIntent == nil })
    }

    @Test func togglingKeepsOtherStylesAndTheSelection() throws {
        var italic = AttributedString("Word")
        italic.inlinePresentationIntent = .emphasized
        let text = italic + AttributedString(" rest")
        let selection = try range(of: "Word", in: text)
        let edit = try #require(NoteFormatter.apply(.toggle(.bold), to: text, selection: selection))
        #expect(try state(edit.text, "Word").traits == [.bold, .italic])
        #expect(String(edit.text[edit.selection].characters) == "Word")
    }

    @Test func underlineTogglesItsOwnAttribute() throws {
        let text = AttributedString("Under")
        let on = try #require(NoteFormatter.apply(.toggle(.underline), to: text, selection: all(text)))
        #expect(on.text.runs.first?.underline == true)
        let off = try #require(NoteFormatter.apply(.toggle(.underline), to: on.text, selection: on.selection))
        #expect(off.text.runs.first?.underline == nil)
    }

    /// With nothing selected, the text doesn't change; the next typed text gets the style.
    @Test func aCaretTogglesTheTypingStyle() throws {
        let text = AttributedString("Plain")
        let caret = text.endIndex..<text.endIndex
        let edit = try #require(NoteFormatter.apply(.toggle(.italic), to: text, selection: caret))
        #expect(edit.text == text)
        #expect(edit.typingTraits == [.italic])
    }

    // MARK: - Highlights, comments, the date

    @Test func highlightsAndCommentsNeedSelectedText() throws {
        let text = AttributedString("Words here")
        let caret = text.startIndex..<text.startIndex
        #expect(NoteFormatter.apply(.highlight("#F5C542"), to: text, selection: caret) == nil)
        #expect(NoteFormatter.addComment("Why?", to: text, selection: caret) == nil)

        let words = try range(of: "Words", in: text)
        let lit = try #require(NoteFormatter.apply(.highlight("#F5C542"), to: text, selection: words))
        #expect(try state(lit.text, "Words").highlight == "#F5C542")
        let cleared = try #require(NoteFormatter.apply(.highlight(nil), to: lit.text, selection: lit.selection))
        #expect(cleared.text.runs.allSatisfy { $0.highlight == nil })

        let noted = try #require(NoteFormatter.addComment("  Why?  ", to: text, selection: words))
        #expect(noted.text[try range(of: "Words", in: noted.text)].comment == "Why?")
        let uncommented = try #require(NoteFormatter.addComment("  ", to: noted.text, selection: noted.selection))
        #expect(uncommented.text.runs.allSatisfy { $0.comment == nil })
    }

    @Test func theDateIsInsertedAtTheCaret() throws {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try #require(TimeZone(identifier: "UTC"))
        let date = try #require(utc.date(from: DateComponents(year: 2026, month: 11, day: 18, hour: 14, minute: 30)))
        let words = NoteFormatter.dateText(date, locale: Locale(identifier: "en_US"), calendar: utc, timeZone: utc.timeZone)
        #expect(words.contains("Nov 18, 2026"))
        #expect(!words.contains("["))

        let text = AttributedString("Met ")
        let edit = NoteFormatter.insert(words, into: text, replacing: text.endIndex..<text.endIndex)
        #expect(String(edit.text.characters) == "Met " + words)
        #expect(edit.selection.isEmpty && edit.selection.lowerBound == edit.text.endIndex)
    }

    // MARK: - Paragraph styles

    /// Helix set a heading's font on the selected characters only.
    @Test func aParagraphStyleTakesTheWholeLine() throws {
        let text = AttributedString("Big plan here\nNext line")
        let edit = try #require(NoteFormatter.apply(.setBlock(.title), to: text, selection: try range(of: "plan", in: text)))
        #expect(try state(edit.text, "Big").block == .title)
        #expect(try state(edit.text, "here").block == .title)
        #expect(try state(edit.text, "Next").block == .body)
    }

    @Test func everyBlockStyleCanBeSetAndRead() throws {
        for style in [NoteBlockStyle.title, .heading, .subheading, .codeBlock, .quote, .body] {
            let text = AttributedString("Line")
            let edit = try #require(NoteFormatter.apply(.setBlock(style), to: text, selection: all(text)))
            #expect(try state(edit.text, "Line").block == style)
        }
    }

    /// A selection that ends right at the start of a line doesn't take that line.
    @Test func aSelectionEndingAtALineStartLeavesThatLine() throws {
        let text = AttributedString("One\nTwo")
        let one = try range(of: "One\n", in: text)
        let edit = try #require(NoteFormatter.apply(.setBlock(.heading), to: text, selection: one))
        #expect(try state(edit.text, "One").block == .heading)
        #expect(try state(edit.text, "Two").block == .body)
    }

    // MARK: - Lists

    @Test func linesBecomeOneNumberedList() throws {
        let text = AttributedString("First\nSecond\nThird")
        let edit = try #require(NoteFormatter.apply(.setList(.numbered), to: text, selection: all(text)))
        #expect(edit.text.runs.allSatisfy { NoteFormattingState.listKind($0.presentationIntent, checklist: $0.checklist) == .numbered })
        let lists = Set(edit.text.runs.compactMap { run in
            run.presentationIntent?.components.first { $0.kind == .orderedList }?.identity
        })
        #expect(lists.count == 1)
        let ordinals = edit.text.runs.compactMap { run -> Int? in
            guard case .listItem(let ordinal)? = run.presentationIntent?.components.first?.kind else { return nil }
            return ordinal
        }
        #expect(ordinals == [1, 2, 3])
    }

    @Test func theSameListAgainTakesTheLinesOut() throws {
        let text = AttributedString("Milk\nEggs")
        let on = try #require(NoteFormatter.apply(.setList(.bulleted), to: text, selection: all(text)))
        let off = try #require(NoteFormatter.apply(.setList(.bulleted), to: on.text, selection: on.selection))
        #expect(off.text.runs.allSatisfy { $0.presentationIntent == nil })
    }

    @Test func checklistItemsStartUnticked() throws {
        let text = AttributedString("Call\nWrite")
        let edit = try #require(NoteFormatter.apply(.setList(.checklist), to: text, selection: all(text)))
        #expect(edit.text.runs.allSatisfy { $0.checklist == false })
        #expect(try state(edit.text, "Call").list == .checklist)
    }

    /// As in Apple Notes' style menu, Body takes a line out of its list.
    @Test func bodyTakesALineOutOfItsList() throws {
        let text = AttributedString("Call")
        let checklist = try #require(NoteFormatter.apply(.setList(.checklist), to: text, selection: all(text)))
        let body = try #require(NoteFormatter.apply(.setBlock(.body), to: checklist.text, selection: checklist.selection))
        #expect(try state(body.text, "Call").list == .none)
        #expect(body.text.runs.first?.checklist == nil)
    }

    // MARK: - Helix's typed prefixes

    @Test func helixPrefixesBecomeRealLists() throws {
        let typed = AttributedString("Shopping\n• Milk\n– Eggs\n1. First\n2. Second\n- [ ] Call\n- [x] Done\n❝ Quoted\nEnd")
        let text = NoteFormatter.listsFromTypedPrefixes(in: typed)
        #expect(String(text.characters) == "Shopping\nMilk\nEggs\nFirst\nSecond\nCall\nDone\nQuoted\nEnd")
        #expect(try state(text, "Shopping").list == .none)
        #expect(try state(text, "Milk").list == .bulleted)
        #expect(try state(text, "Eggs").list == .bulleted)
        #expect(try state(text, "First").list == .numbered)
        #expect(try state(text, "Second").list == .numbered)
        #expect(try state(text, "Call").list == .checklist)
        #expect(text[try range(of: "Call", in: text)].checklist == false)
        #expect(text[try range(of: "Done", in: text)].checklist == true)
        #expect(try state(text, "Quoted").block == .quote)
        #expect(try state(text, "End").block == .body)
    }

    /// Neighbouring bullet lines are one list; a plain line between starts a new one.
    @Test func neighbouringPrefixesShareOneList() throws {
        let text = NoteFormatter.listsFromTypedPrefixes(in: AttributedString("• A\n• B\nGap\n• C"))
        func listID(_ words: String) throws -> Int? {
            text[try range(of: words, in: text)].presentationIntent?.components.first { $0.kind == .unorderedList }?.identity
        }
        #expect(try listID("A") == listID("B"))
        #expect(try listID("A") != listID("C"))
    }

    @Test func textWithoutPrefixesIsUnchanged() {
        let text = AttributedString("A line with • inside and 3. inside")
        #expect(NoteFormatter.listsFromTypedPrefixes(in: text) == text)
    }
}

struct NoteFormatterPictureRemovalTests {

    private func caret(_ offset: Int, in text: AttributedString) -> Range<AttributedString.Index> {
        let index = text.characters.index(text.startIndex, offsetBy: offset)
        return index..<index
    }

    /// The attachment list's Remove takes the picture out of the text, so the session trashes it.
    @Test func removingAPictureKeepsTheCaretInPlace() throws {
        let id = UUID()
        let text = AttributedString("Map ") + NoteBodyCodec.pictureAnchor(id) + AttributedString(" here")
        // Caret after "here" (offset 10): one character before it goes.
        let edit = try #require(NoteFormatter.removePicture(id, from: text, selection: caret(10, in: text)))
        #expect(String(edit.text.characters) == "Map  here")
        #expect(NoteBodyCodec.pictureIDs(in: edit.text).isEmpty)
        #expect(NoteFormatter.offsets(of: edit.selection, in: edit.text) == 9..<9)
        // Caret before the picture: it stays put.
        let early = try #require(NoteFormatter.removePicture(id, from: text, selection: caret(2, in: text)))
        #expect(NoteFormatter.offsets(of: early.selection, in: early.text) == 2..<2)
    }

    @Test func aPictureTheTextDoesntShowChangesNothing() {
        let text = AttributedString("No pictures")
        #expect(NoteFormatter.removePicture(UUID(), from: text, selection: text.startIndex..<text.startIndex) == nil)
    }
}
