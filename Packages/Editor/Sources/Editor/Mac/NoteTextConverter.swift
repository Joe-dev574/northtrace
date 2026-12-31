//
//  NoteTextConverter.swift
//  Editor
//
//  Spike 0.5, Mac only: turns a stored note body into what the TextKit 2 text view shows, and
//  the text view's contents back into a stored body.
//  - Showing: the semantic attributes are kept on the text (so typing carries them on), and
//    fonts, colours, picture attachments and list markers are added from them. A list item gets
//    an `NSTextList` (bullet, number, or a box / check for a checklist tick), so TextKit 2 draws
//    the marker and it's never part of the text (decision 4954DC32).
//  - Reading back: only meaning is kept. Bold, italic, monospaced, strikethrough and underline
//    are read from the fonts and line styles (so the Format menu and text pasted from other
//    apps work); sizes, colours and other apps' attributes are dropped. A comment's dotted
//    underline is how a comment is shown, so it's never read back as underline. A pasted
//    picture is stored on the note and its attachment tagged with the new id.
//

#if os(macOS)
import AppKit
import Design
import OSLog
import UniformTypeIdentifiers

public enum NoteTextConverter {

    /// The widest a picture is shown, in points. Taller pictures keep their shape.
    static let maxPictureWidth: CGFloat = 520

    static let pictureKey = NSAttributedString.Key(NoteTextAttributes.PictureAttribute.name)
    private static let commentKey = NSAttributedString.Key(NoteTextAttributes.CommentAttribute.name)
    private static let highlightKey = NSAttributedString.Key(NoteTextAttributes.HighlightAttribute.name)
    private static let underlineKey = NSAttributedString.Key(NoteTextAttributes.UnderlineAttribute.name)
    private static let checklistKey = NSAttributedString.Key(NoteTextAttributes.ChecklistAttribute.name)
    private static let semanticKeys: Set<NSAttributedString.Key> = [
        pictureKey, commentKey, highlightKey, checklistKey, .link, .presentationIntentAttributeName, .inlinePresentationIntent,
    ]

    // MARK: - Showing

    /// The text view's contents for a stored body.
    public static func display(_ text: AttributedString, pictures: NotePictureSource) -> NSAttributedString {
        let semantic: NSMutableAttributedString
        do {
            semantic = NSMutableAttributedString(attributedString: try NSAttributedString(text, including: \.northTrace))
        } catch {
            AppLog.noteEditor.error("Couldn't convert a note body for display: \(error.localizedDescription)")
            semantic = NSMutableAttributedString(string: String(text.characters))
        }
        applyDisplayAttributes(to: semantic, range: NSRange(location: 0, length: semantic.length), pictures: pictures)
        return semantic
    }

    /// Adds fonts, colours and picture attachments from the semantic attributes in `range`.
    public static func applyDisplayAttributes(
        to text: NSMutableAttributedString, range: NSRange, pictures: NotePictureSource
    ) {
        var lists: [Int: NSTextList] = [:]
        text.enumerateAttributes(in: range) { attributes, runRange, _ in
            let presentation = attributes[.presentationIntentAttributeName] as? PresentationIntent
            let block = NoteBlockStyle(presentation)
            let inline = (attributes[.inlinePresentationIntent] as? NSNumber)
                .map { InlinePresentationIntent(rawValue: $0.uintValue) } ?? []
            var display: [NSAttributedString.Key: Any] = [
                .font: font(for: block, inline: inline),
                .foregroundColor: block == .quote ? NSColor.secondaryLabelColor : NSColor.labelColor,
            ]
            if inline.contains(.strikethrough) {
                display[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            }
            if let hex = attributes[highlightKey] as? String, let color = HexColor(hex) {
                display[.backgroundColor] = NSColor(srgbRed: CGFloat(color.red) / 255, green: CGFloat(color.green) / 255,
                                                    blue: CGFloat(color.blue) / 255, alpha: 0.35)
            }
            if attributes[underlineKey] as? Bool == true {
                display[.underlineStyle] = NSUnderlineStyle.single.rawValue
            } else if attributes[commentKey] != nil {
                display[.underlineStyle] = NSUnderlineStyle.single.union(.patternDot).rawValue
            }
            if let id = attributes[pictureKey] as? UUID {
                display[.attachment] = attachment(for: id, pictures: pictures)
            }
            if let list = textList(for: presentation, ticked: attributes[checklistKey] as? Bool, lists: &lists) {
                let paragraph = NSMutableParagraphStyle()
                paragraph.textLists = [list]
                display[.paragraphStyle] = paragraph
            } else {
                display[.paragraphStyle] = NSParagraphStyle.default
            }
            text.addAttributes(display, range: runRange)
        }
    }

    /// The list a line is drawn in: one `NSTextList` per stored list, so numbering runs on
    /// across its items. Each checklist item gets its own box or check.
    private static func textList(for intent: PresentationIntent?, ticked: Bool?, lists: inout [Int: NSTextList]) -> NSTextList? {
        guard let list = intent?.components.first(where: { $0.kind == .orderedList || $0.kind == .unorderedList })
        else { return nil }
        if let ticked { return NSTextList(markerFormat: ticked ? .check : .box, options: 0) }
        if let existing = lists[list.identity] { return existing }
        let made = NSTextList(markerFormat: list.kind == .orderedList ? .decimal : .disc, options: 0)
        lists[list.identity] = made
        return made
    }

    /// The attributes the next typed text gets: `traits` in `paragraph`. Built through the same
    /// display path as stored text, so typing and reading back always agree.
    public static func typingAttributes(traits: Set<NoteInlineTrait>, paragraph: NoteParagraph) -> [NSAttributedString.Key: Any] {
        var sample = AttributedString(" ")
        var intent: InlinePresentationIntent = []
        if traits.contains(.bold) { intent.insert(.stronglyEmphasized) }
        if traits.contains(.italic) { intent.insert(.emphasized) }
        if traits.contains(.strikethrough) { intent.insert(.strikethrough) }
        if traits.contains(.code) { intent.insert(.code) }
        sample.inlinePresentationIntent = intent.isEmpty ? nil : intent
        sample.underline = traits.contains(.underline) ? true : nil
        sample.presentationIntent = paragraph.intent
        sample.checklist = paragraph.checklist
        return display(sample, pictures: .none).attributes(at: 0, effectiveRange: nil)
    }

    /// The font for a run, from the system text styles (so the person's text size applies).
    static func font(for block: NoteBlockStyle, inline: InlinePresentationIntent) -> NSFont {
        let base: NSFont = switch block {
        case .title: .preferredFont(forTextStyle: .title1)
        case .heading: .preferredFont(forTextStyle: .title2)
        case .subheading: .preferredFont(forTextStyle: .title3)
        case .body, .quote, .codeBlock: .preferredFont(forTextStyle: .body)
        }
        if block.isMonospacedByStyle || inline.contains(.code) {
            return .monospacedSystemFont(ofSize: base.pointSize, weight: inline.contains(.stronglyEmphasized) ? .bold : .regular)
        }
        var traits = base.fontDescriptor.symbolicTraits
        if block.isBoldByStyle || inline.contains(.stronglyEmphasized) { traits.insert(.bold) }
        if inline.contains(.emphasized) { traits.insert(.italic) }
        return NSFont(descriptor: base.fontDescriptor.withSymbolicTraits(traits), size: base.pointSize) ?? base
    }

    private static func attachment(for id: UUID, pictures: NotePictureSource) -> NSTextAttachment {
        let attachment = NSTextAttachment()
        // A picture still on its way from iCloud shows a placeholder until the note reloads.
        let image = pictures.data(id).flatMap(NSImage.init(data:))
            ?? NSImage(systemSymbolName: "photo", accessibilityDescription: nil)
        attachment.image = image
        if let size = image?.size, size.width > 0 {
            let scale = min(1, maxPictureWidth / size.width)
            attachment.bounds = CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale)
        }
        return attachment
    }

    // MARK: - Reading back

    /// Gives every picture pasted or dropped into `text` an id: stores it through `pictures`
    /// and tags its attachment. A picture that can't be stored is removed from the text.
    /// Returns `true` if the text changed.
    @discardableResult
    public static func adoptNewPictures(in text: NSMutableAttributedString, pictures: NotePictureSource) -> Bool {
        var found: [(NSRange, NSTextAttachment)] = []
        text.enumerateAttribute(.attachment, in: NSRange(location: 0, length: text.length)) { value, range, _ in
            guard let attachment = value as? NSTextAttachment, text.attribute(pictureKey, at: range.location, effectiveRange: nil) == nil
            else { return }
            found.append((range, attachment))
        }
        guard !found.isEmpty else { return false }
        for (range, attachment) in found.reversed() {
            if let (data, type) = pictureData(of: attachment), let id = pictures.add(data, type) {
                text.addAttribute(pictureKey, value: id, range: range)
            } else {
                AppLog.pictures.error("A pasted picture couldn't be stored, so it was left out")
                text.deleteCharacters(in: range)
            }
        }
        return true
    }

    /// The stored body for the text view's contents.
    public static func storedText(from text: NSAttributedString) -> AttributedString {
        let clean = NSMutableAttributedString(string: text.string)
        text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { attributes, range, _ in
            var kept = attributes.filter { semanticKeys.contains($0.key) }
            // Links pasted from other apps may be strings.
            if let link = kept[.link] as? String { kept[.link] = URL(string: link) }
            // An attachment character that isn't one of the note's pictures carries nothing.
            if attributes[.attachment] != nil, kept[pictureKey] == nil { return }
            let block = NoteBlockStyle(kept[.presentationIntentAttributeName] as? PresentationIntent)
            let traits = (attributes[.font] as? NSFont)?.fontDescriptor.symbolicTraits ?? []
            let struck = (attributes[.strikethroughStyle] as? Int ?? 0) != 0
            let underline = NSUnderlineStyle(rawValue: attributes[.underlineStyle] as? Int ?? 0)
            if !underline.isEmpty && !underline.contains(.patternDot) {
                kept[underlineKey] = true
            }
            if let intent = NoteInlineStyle.intent(
                bold: traits.contains(.bold), italic: traits.contains(.italic),
                monospaced: traits.contains(.monoSpace), strikethrough: struck, in: block
            ) {
                kept[.inlinePresentationIntent] = NSNumber(value: intent.rawValue)
            } else {
                kept[.inlinePresentationIntent] = nil
            }
            clean.addAttributes(kept.compactMapValues { $0 }, range: range)
        }
        do {
            var result = try AttributedString(clean, including: \.northTrace)
            // Drop the attachment characters of pictures that couldn't be kept.
            let orphans = result.characters.indices.filter {
                result.characters[$0] == NoteBodyCodec.attachmentCharacter && result[$0..<result.characters.index(after: $0)].picture == nil
            }
            for index in orphans.reversed() { result.characters.remove(at: index) }
            return result
        } catch {
            AppLog.noteEditor.error("Couldn't read the note's text back: \(error.localizedDescription)")
            return AttributedString(text.string)
        }
    }

    /// The bytes and type of a pasted picture. Formats meant for screens are kept as they
    /// are; anything else (a TIFF from a screenshot, for example) is stored as PNG.
    private static func pictureData(of attachment: NSTextAttachment) -> (Data, UTType)? {
        let wrapper = attachment.fileWrapper
        let fileType = attachment.fileType.flatMap(UTType.init)
            ?? wrapper?.preferredFilename.flatMap { UTType(filenameExtension: ($0 as NSString).pathExtension) }
        if let data = attachment.contents ?? wrapper?.regularFileContents, let fileType,
           [.png, .jpeg, .heic, .gif].contains(where: fileType.conforms(to:)) {
            return (data, fileType)
        }
        let image = attachment.image ?? (attachment.contents ?? wrapper?.regularFileContents).flatMap(NSImage.init(data:))
        guard let tiff = image?.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else { return nil }
        return (png, .png)
    }
}
#endif
