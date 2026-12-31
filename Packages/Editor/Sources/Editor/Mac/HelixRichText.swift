//
//  HelixRichText.swift
//  Editor
//
//  Phase 3, Mac only: turns a Helix 1 Compose note's RTF into NorthTrace's stored body
//  (`NoteBodyCodec`), for `HelixImporter` in Core (decision C30ACB09). Helix stored
//  appearance (fonts and sizes, Gains #132), comments as character positions beside the text
//  (#128) and pictures as `[helix-image:UUID]` markers (#129). Here, once:
//  - fonts become meaning (bold, italic, code), the way the editor reads text back;
//  - a paragraph set clearly larger than the note's body text becomes a heading;
//  - each comment becomes a `comment` attribute on its own words;
//  - each picture marker becomes an attachment character carrying the picture's id.
//  - a table's rows become lines with cells separated by " | " (Phase 5, file 61: tables live in
//    Markdown notes);
//  - typed list prefixes ("• ", "– ", "1. ", "- [ ] ", "❝ ") become list structure and quotes
//    (Phase 5, file 57; decision 4954DC32).
//

#if os(macOS)
import AppKit
import Design
import OSLog

public enum HelixRichText {

    /// Helix's comment positions: a UTF-16 range of the decoded text, and the comment.
    public typealias Comment = (location: Int, length: Int, text: String)

    /// The stored body for `rtf` and its words, or nil if it can't be read as RTF.
    public static func storedBody(rtf: String, comments: [Comment]) -> (content: String, plainText: String)? {
        guard let data = rtf.data(using: .utf8),
              let decoded = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil)
        else {
            AppLog.importer.error("A Helix note's rich text couldn't be read")
            return nil
        }
        let text = NSMutableAttributedString(attributedString: decoded)
        addComments(comments, to: text)
        flattenTables(in: text)
        markHeadings(in: text)
        anchorPictures(in: text)
        // Helix typed its lists as prefixes ("• ", "1. ", "- [ ] "); they become real lists here,
        // once (decision 4954DC32).
        return NoteBodyCodec.stored(NoteFormatter.listsFromTypedPrefixes(in: NoteTextConverter.storedText(from: text)))
    }

    private static let commentKey = NSAttributedString.Key(NoteTextAttributes.CommentAttribute.name)
    private static let pictureKey = NSAttributedString.Key(NoteTextAttributes.PictureAttribute.name)

    /// A table's rows become lines, cells separated by " | " (decision 2026-11-20: tables live in
    /// Markdown notes; TextKit 2 can't draw NSTextTable). Each cell is its own paragraph; the
    /// line break between two cells of one row becomes the separator, so the cells' own
    /// attributes (comments, bold) stay on their words.
    private static func flattenTables(in text: NSMutableAttributedString) {
        let string = text.string as NSString
        var cells: [(table: ObjectIdentifier, row: Int, paragraph: NSRange)] = []
        string.enumerateSubstrings(in: NSRange(location: 0, length: string.length), options: [.byParagraphs, .substringNotRequired]) { _, _, enclosing, _ in
            guard enclosing.length > 0,
                  let style = text.attribute(.paragraphStyle, at: enclosing.location, effectiveRange: nil) as? NSParagraphStyle,
                  let block = style.textBlocks.last as? NSTextTableBlock
            else { return }
            cells.append((ObjectIdentifier(block.table), block.startingRow, enclosing))
        }
        for (cell, next) in zip(cells, cells.dropFirst()).reversed() where cell.table == next.table && cell.row == next.row {
            let lineBreak = NSRange(location: NSMaxRange(cell.paragraph) - 1, length: 1)
            guard string.substring(with: lineBreak) == "\n" else { continue }
            let attributes = text.attributes(at: lineBreak.location, effectiveRange: nil)
            text.replaceCharacters(in: lineBreak, with: NSAttributedString(string: " | ", attributes: attributes))
        }
    }

    /// Comments go on before anything changes length, while Helix's positions still match.
    private static func addComments(_ comments: [Comment], to text: NSMutableAttributedString) {
        for comment in comments {
            let range = NSRange(location: comment.location, length: comment.length)
            guard range.length > 0, NSMaxRange(range) <= text.length else {
                AppLog.importer.notice("A Helix comment pointed past the end of its note and was left out")
                continue
            }
            text.addAttribute(commentKey, value: comment.text, range: range)
        }
    }

    /// A paragraph whose largest font is clearly bigger than the body text becomes a heading:
    /// 1.6× or more a title, 1.3× a heading, 1.12× a subheading.
    private static func markHeadings(in text: NSMutableAttributedString) {
        let body = bodyFontSize(of: text)
        guard body > 0 else { return }
        let string = text.string as NSString
        var location = 0, identity = 1
        while location < string.length {
            let paragraph = string.paragraphRange(for: NSRange(location: location, length: 0))
            var largest: CGFloat = 0
            text.enumerateAttribute(.font, in: paragraph) { value, _, _ in
                if let font = value as? NSFont { largest = max(largest, font.pointSize) }
            }
            let ratio = largest / body
            let level = ratio >= 1.6 ? 1 : ratio >= 1.3 ? 2 : ratio >= 1.12 ? 3 : 0
            let hasWords = !string.substring(with: paragraph).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if level > 0, hasWords {
                text.addAttribute(.presentationIntentAttributeName,
                                  value: PresentationIntent(.header(level: level), identity: identity), range: paragraph)
                identity += 1
            }
            location = NSMaxRange(paragraph)
        }
    }

    /// The size most of the text is set in.
    private static func bodyFontSize(of text: NSAttributedString) -> CGFloat {
        var lengths: [CGFloat: Int] = [:]
        text.enumerateAttribute(.font, in: NSRange(location: 0, length: text.length)) { value, range, _ in
            if let font = value as? NSFont { lengths[font.pointSize, default: 0] += range.length }
        }
        return lengths.max { $0.value < $1.value }?.key ?? 0
    }

    nonisolated(unsafe) private static let markerPattern = /\[helix-image:([0-9A-Fa-f-]{36})\]/

    /// Replaces each `[helix-image:UUID]` marker with an attachment character carrying the id.
    private static func anchorPictures(in text: NSMutableAttributedString) {
        let string = text.string
        let matches = string.matches(of: markerPattern).reversed()
        for match in matches {
            guard let id = UUID(uuidString: String(match.1)) else { continue }
            let range = NSRange(match.range, in: string)
            var attributes = text.attributes(at: range.location, effectiveRange: nil)
            attributes[pictureKey] = id
            text.replaceCharacters(in: range, with: NSAttributedString(string: String(NoteBodyCodec.attachmentCharacter), attributes: attributes))
        }
    }
}
#endif
