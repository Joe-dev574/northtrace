//
//  NoteDocument.swift
//  Editor
//
//  New for Phase 5, file 69 (replaces the rich-text half of Helix 1's ExportService.swift): a
//  rich-text note as a document to share or print. It starts from the same display text as the
//  editor (`NoteTextConverter.display`), then:
//  - puts the title above the text in the Title style when the text doesn't start with it;
//  - gives each picture its original bytes, so an RTFD file keeps the picture itself (the
//    editor's attachments hold only an on-screen image);
//  - drops text colours, which are the system's dynamic label colours: in Dark Mode they would
//    print, or open elsewhere, as white text. Highlights are kept.
//  Helix wrote plain RTF, which can't hold pictures, so a shared note lost them, and it always
//  added the title in an 18-point bold font, even when the text already started with it.
//

#if os(macOS)
import AppKit
import ImageIO
import UniformTypeIdentifiers

public enum NoteDocument {

    /// The note's text, ready to write as RTF / RTFD or to print.
    /// - Parameter titleLine: the title to put above the text, or `nil` when the text already
    ///   starts with it (`NoteExport.needsTitleLine` in Core decides).
    public static func attributed(_ text: AttributedString, titleLine: String?, pictures: NotePictureSource) -> NSAttributedString {
        let document = NSMutableAttributedString(attributedString: NoteTextConverter.display(text, pictures: pictures))
        let whole = NSRange(location: 0, length: document.length)
        document.removeAttribute(.foregroundColor, range: whole)
        var number = 0
        document.enumerateAttribute(NoteTextConverter.pictureKey, in: whole) { value, range, _ in
            guard let id = value as? UUID, let data = pictures.data(id) else { return }
            number += 1
            let wrapper = FileWrapper(regularFileWithContents: data)
            wrapper.preferredFilename = "Picture \(number).\(fileExtension(of: data))"
            let attachment = NSTextAttachment(fileWrapper: wrapper)
            // Keep the size the editor shows. Not its image: setting `image` replaces the
            // file wrapper, and with it the picture's own bytes.
            if let shown = document.attribute(.attachment, at: range.location, effectiveRange: nil) as? NSTextAttachment {
                attachment.bounds = shown.bounds
            }
            document.addAttribute(.attachment, value: attachment, range: range)
        }
        if let titleLine {
            let title = NSAttributedString(string: titleLine + "\n", attributes: [
                .font: NoteTextConverter.font(for: .title, inline: []),
            ])
            document.insert(title, at: 0)
        }
        return document
    }

    /// Whether the document holds pictures, so it needs RTFD rather than RTF.
    public static func hasPictures(_ document: NSAttributedString) -> Bool {
        var found = false
        document.enumerateAttribute(.attachment, in: NSRange(location: 0, length: document.length)) { value, _, stop in
            if value != nil { found = true; stop.pointee = true }
        }
        return found
    }

    /// The document as RTF: words and formatting, no pictures.
    public static func rtf(_ document: NSAttributedString) -> Data? {
        document.rtf(from: NSRange(location: 0, length: document.length), documentAttributes: [:])
    }

    /// The document as an RTFD package: the RTF and each picture's file.
    public static func rtfd(_ document: NSAttributedString) -> FileWrapper? {
        document.rtfdFileWrapper(from: NSRange(location: 0, length: document.length), documentAttributes: [:])
    }

    /// The extension a picture's bytes are saved under, from what the bytes are.
    private static func fileExtension(of data: Data) -> String {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let identifier = CGImageSourceGetType(source) as String?,
              let ext = UTType(identifier)?.preferredFilenameExtension else { return "png" }
        return ext
    }
}
#endif
