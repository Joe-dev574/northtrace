#if os(macOS)
import AppKit
import Foundation
import Testing
import UniformTypeIdentifiers
@testable import Editor

/// The Mac text view's round trip: stored body → shown text → stored body.
struct NoteTextConverterTests {

    private func pngData() throws -> Data {
        let image = NSImage(size: NSSize(width: 4, height: 4), flipped: false) { rect in
            NSColor.systemBlue.setFill()
            rect.fill()
            return true
        }
        let tiff = try #require(image.tiffRepresentation)
        return try #require(NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]))
    }

    @Test func aStoredBodySurvivesTheTextView() throws {
        let picture = UUID()
        let data = try pngData()
        var heading = AttributedString("Plan\n")
        heading.presentationIntent = PresentationIntent(.header(level: 1), identity: 1)
        var bold = AttributedString("Bold")
        bold.inlinePresentationIntent = .stronglyEmphasized
        var noted = AttributedString(" noted")
        noted.comment = "Check"
        let body = heading + bold + noted + AttributedString(" ") + NoteBodyCodec.pictureAnchor(picture) + AttributedString(" end")

        let shown = NoteTextConverter.display(body, pictures: NotePictureSource(data: { $0 == picture ? data : nil }, add: { _, _ in nil }))
        let attachmentIndex = (shown.string as NSString).range(of: String(NoteBodyCodec.attachmentCharacter)).location
        #expect(shown.attribute(.attachment, at: attachmentIndex, effectiveRange: nil) is NSTextAttachment)
        let headingFont = try #require(shown.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
        #expect(headingFont.fontDescriptor.symbolicTraits.contains(.bold))

        #expect(NoteTextConverter.storedText(from: shown) == body)
    }

    /// Underline survives the text view; a comment's dotted underline is never read as underline.
    @Test func underlineIsKeptAndCommentsAreNotUnderline() throws {
        var under = AttributedString("Under")
        under.underline = true
        var noted = AttributedString(" noted")
        noted.comment = "Check"
        let body = under + noted
        let shown = NoteTextConverter.display(body, pictures: NotePictureSource(data: { _ in nil }, add: { _, _ in nil }))
        #expect(shown.attribute(.underlineStyle, at: 0, effectiveRange: nil) as? Int == NSUnderlineStyle.single.rawValue)
        #expect(NoteTextConverter.storedText(from: shown) == body)

        // ⌘U from the Format menu sets the line style, which is read back as underline.
        let typed = NSMutableAttributedString(string: "Hello")
        typed.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: NSRange(location: 0, length: 5))
        #expect(NoteTextConverter.storedText(from: typed).runs.first?.underline == true)
    }

    /// Lists are drawn by TextKit from an `NSTextList` per stored list; the markers never enter
    /// the text, and the body comes back unchanged.
    @Test func listsAreDrawnAndSurviveTheTextView() throws {
        func listed(_ words: String, _ kind: NoteListKind) throws -> AttributedString {
            let text = AttributedString(words)
            return try #require(NoteFormatter.apply(.setList(kind), to: text, selection: text.startIndex..<text.endIndex)).text
        }
        var ticked = try listed("Done", .checklist)
        ticked.checklist = true
        let body = try listed("One\nTwo\n", .numbered) + ticked
        let shown = NoteTextConverter.display(body, pictures: NotePictureSource(data: { _ in nil }, add: { _, _ in nil }))
        #expect(shown.string == "One\nTwo\nDone")
        func list(at index: Int) -> NSTextList? {
            (shown.attribute(.paragraphStyle, at: index, effectiveRange: nil) as? NSParagraphStyle)?.textLists.first
        }
        #expect(list(at: 0)?.markerFormat == .decimal)
        #expect(list(at: 0) === list(at: 4))         // one list, so numbering runs on
        #expect(list(at: 8)?.markerFormat == .check)
        #expect(NoteTextConverter.storedText(from: shown) == body)
    }

    /// Bold from the Format menu (a font change) is kept as meaning; the size is not.
    @Test func formattingIsReadFromFonts() {
        let typed = NSMutableAttributedString(string: "Hello world")
        typed.addAttribute(.font, value: NSFont.boldSystemFont(ofSize: 31), range: NSRange(location: 0, length: 5))
        typed.addAttribute(.foregroundColor, value: NSColor.red, range: NSRange(location: 0, length: 11))
        let stored = NoteTextConverter.storedText(from: typed)
        #expect(stored.runs.count == 2)
        #expect(stored[stored.range(of: "Hello")!].inlinePresentationIntent == .stronglyEmphasized)
        #expect(stored[stored.range(of: "world")!].inlinePresentationIntent == nil)
        #expect(NoteBodyCodec.decode(NoteBodyCodec.encode(stored)) == stored)
    }

    @Test func aPastedPictureIsStoredAndAnchored() throws {
        let data = try pngData()
        var added: [Data] = []
        let id = UUID()
        let source = NotePictureSource(data: { _ in nil }, add: { bytes, type in
            #expect(type == .png)
            added.append(bytes)
            return id
        })
        let attachment = NSTextAttachment(data: data, ofType: UTType.png.identifier)
        let text = NSMutableAttributedString(string: "A ")
        text.append(NSAttributedString(attachment: attachment))

        #expect(NoteTextConverter.adoptNewPictures(in: text, pictures: source))
        #expect(added == [data])
        #expect(NoteBodyCodec.pictureIDs(in: NoteTextConverter.storedText(from: text)) == [id])
        // Already adopted: nothing more is stored.
        #expect(!NoteTextConverter.adoptNewPictures(in: text, pictures: source))
    }

    @Test func aPictureThatCantBeStoredIsLeftOut() throws {
        let text = NSMutableAttributedString(string: "A ")
        text.append(NSAttributedString(attachment: NSTextAttachment(data: try pngData(), ofType: UTType.png.identifier)))
        NoteTextConverter.adoptNewPictures(in: text, pictures: .none)
        #expect(text.string == "A ")
    }
}
#endif
