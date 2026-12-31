import Foundation
import Testing
@testable import Editor

struct NoteBodyLayoutTests {

    private func texts(_ blocks: [NoteBlock]) -> [String] {
        blocks.compactMap {
            if case .text(let text, _) = $0.content { String(text.characters) } else { nil }
        }
    }

    @Test func paragraphsKeepTheirStyleAndBlankLines() {
        var heading = AttributedString("Plan\n")
        heading.presentationIntent = PresentationIntent(.header(level: 1), identity: 1)
        let body = heading + AttributedString("First\n\nSecond")
        let blocks = NoteBodyLayout.blocks(from: body)
        #expect(texts(blocks) == ["Plan", "First", "", "Second"])
        guard case .text(_, let style) = blocks[0].content else { Issue.record("Expected text"); return }
        #expect(style == .title)
        #expect(blocks.map(\.id) == [0, 1, 2, 3])
    }

    @Test func aPictureIsABlockOfItsOwn() {
        let picture = UUID()
        let body = AttributedString("Before ") + NoteBodyCodec.pictureAnchor(picture) + AttributedString(" after\n")
            + NoteBodyCodec.pictureAnchor(picture)
        let blocks = NoteBodyLayout.blocks(from: body)
        #expect(blocks.map(\.content) == [
            .text(AttributedString("Before "), .body),
            .picture(picture),
            .text(AttributedString(" after"), .body),
            .picture(picture),
        ])
    }

    @Test func aTrailingLineBreakAddsNothing() {
        #expect(texts(NoteBodyLayout.blocks(from: AttributedString("One\n"))) == ["One"])
        #expect(NoteBodyLayout.blocks(from: AttributedString()).isEmpty)
    }

    /// The reader shows stored meaning: bold stays bold, and a heading is bold by its style.
    @Test func formattingBecomesFonts() {
        var bold = AttributedString("Bold")
        bold.inlinePresentationIntent = .stronglyEmphasized
        var marked = AttributedString(" marked")
        marked.highlight = "#F5C542"
        let styled = NoteBodyView.styled(bold + marked, as: .body)
        #expect(styled.runs.allSatisfy { $0.font != nil })
        #expect(styled.runs.contains { $0.backgroundColor != nil })
    }
}
