import Foundation
import Testing
@testable import Editor

struct NoteTextStyleTests {

    @Test func headingsCodeAndQuotesHaveTheirStyles() {
        #expect(NoteBlockStyle(nil) == .body)
        #expect(NoteBlockStyle(PresentationIntent(.header(level: 1), identity: 1)) == .title)
        #expect(NoteBlockStyle(PresentationIntent(.header(level: 2), identity: 1)) == .heading)
        #expect(NoteBlockStyle(PresentationIntent(.header(level: 4), identity: 1)) == .subheading)
        #expect(NoteBlockStyle(PresentationIntent(.codeBlock(languageHint: nil), identity: 1)) == .codeBlock)
        #expect(NoteBlockStyle(PresentationIntent(.blockQuote, identity: 1)) == .quote)
        #expect(NoteBlockStyle(PresentationIntent(.paragraph, identity: 1)) == .body)
    }

    /// A heading's bold font and a code block's monospaced font aren't stored as formatting.
    @Test func fontsByStyleAreNotFormatting() {
        #expect(NoteInlineStyle.intent(bold: true, italic: false, monospaced: false, strikethrough: false, in: .title) == nil)
        #expect(NoteInlineStyle.intent(bold: false, italic: false, monospaced: true, strikethrough: false, in: .codeBlock) == nil)
        #expect(NoteInlineStyle.intent(bold: true, italic: false, monospaced: false, strikethrough: false, in: .body) == .stronglyEmphasized)
    }

    @Test func formattingCombines() {
        let intent = NoteInlineStyle.intent(bold: true, italic: true, monospaced: true, strikethrough: true, in: .body)
        #expect(intent == [.stronglyEmphasized, .emphasized, .code, .strikethrough])
        #expect(NoteInlineStyle.intent(bold: false, italic: false, monospaced: false, strikethrough: false, in: .body) == nil)
    }
}
