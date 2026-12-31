#if os(macOS)
import AppKit
import Foundation
import Testing
@testable import Editor

/// A rich-text note as a document to share or print.
struct NoteDocumentTests {

    private func pngData() throws -> Data {
        let image = NSImage(size: NSSize(width: 4, height: 4), flipped: false) { rect in
            NSColor.systemGreen.setFill()
            rect.fill()
            return true
        }
        let tiff = try #require(image.tiffRepresentation)
        return try #require(NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]))
    }

    @Test func aPlainNoteBecomesRTFWithItsTitleOnTop() throws {
        let document = NoteDocument.attributed(AttributedString("Milk and bread"), titleLine: "Groceries", pictures: .none)
        #expect(document.string == "Groceries\nMilk and bread")
        #expect(!NoteDocument.hasPictures(document))
        let rtf = try #require(NoteDocument.rtf(document))
        #expect(String(decoding: rtf.prefix(5), as: UTF8.self) == "{\\rtf")
    }

    /// The editor's attachments hold only an on-screen image; the document carries the bytes.
    @Test func picturesTravelWithTheirOwnBytesInAnRTFDPackage() throws {
        let id = UUID()
        let data = try pngData()
        let pictures = NotePictureSource(data: { $0 == id ? data : nil }, add: { _, _ in nil })
        let text = AttributedString("Map ") + NoteBodyCodec.pictureAnchor(id)
        let document = NoteDocument.attributed(text, titleLine: nil, pictures: pictures)
        #expect(NoteDocument.hasPictures(document))
        let attachment = try #require(document.attribute(.attachment, at: 4, effectiveRange: nil) as? NSTextAttachment)
        #expect(attachment.fileWrapper?.regularFileContents == data)
        #expect(attachment.fileWrapper?.preferredFilename == "Picture 1.png")
        let wrapper = try #require(NoteDocument.rtfd(document))
        #expect(wrapper.isDirectory)                         // an RTFD package
        #expect(wrapper.fileWrappers?["Picture 1.png"]?.regularFileContents == data)
    }

    /// Dynamic label colours would print, or open elsewhere, as white text in Dark Mode.
    @Test func textColoursAreLeftOut() {
        let document = NoteDocument.attributed(AttributedString("Words"), titleLine: nil, pictures: .none)
        var colours = 0
        document.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: document.length)) { value, _, _ in
            if value != nil { colours += 1 }
        }
        #expect(colours == 0)
    }
}
#endif
