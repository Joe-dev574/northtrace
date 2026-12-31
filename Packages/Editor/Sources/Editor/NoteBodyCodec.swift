//
//  NoteBodyCodec.swift
//  Editor
//
//  Spike 0.5: the one place a rich-text note's body is turned into the string stored in
//  `Note.content` and back. The stored form is a small JSON envelope with a format version and
//  the `AttributedString`, encoded with `NoteTextScope` so NorthTrace's own attributes survive.
//  Pictures are anchored by an attachment character carrying the picture's id (decision
//  recorded with spike 0.5), not by text markers.
//

import Foundation

/// Encodes and decodes a rich-text note's body. Pure: tested without a database or a view.
public nonisolated enum NoteBodyCodec {

    /// The stored format's version. A change to the format adds a new version and a step that
    /// reads the old one; stored bodies are never rewritten in place by a guess.
    public static let formatVersion = 1

    /// The character that stands for a picture in the text.
    public static let attachmentCharacter: Character = "\u{FFFC}"

    private struct Envelope: Codable {
        var version: Int
        @CodableConfiguration(from: NoteTextScope.self) var text = AttributedString()
    }

    // MARK: - Storing

    /// The string to store in `Note.content`.
    public static func encode(_ text: AttributedString) -> String {
        let envelope = Envelope(version: formatVersion, text: text)
        let encoder = JSONEncoder()
        // Slashes unescaped, so a link to a note (`northtrace://note/<id>`) appears in the stored
        // body as written and the backlinks query in Core can find it.
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(envelope), let string = String(data: data, encoding: .utf8) else {
            // Encoding an AttributedString of known, Codable attributes can't fail in practice;
            // if it ever does, keep the words rather than nothing.
            return String(text.characters)
        }
        return string
    }

    /// The body stored in `Note.content`. Text that isn't an envelope (an empty note, or plain
    /// text written before the body was formatted) reads as plain text, so nothing is lost.
    public static func decode(_ stored: String) -> AttributedString {
        guard stored.hasPrefix("{"), let data = stored.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(Envelope.self, from: data) else {
            return AttributedString(stored)
        }
        return envelope.text
    }

    /// What a note stores for `text`: the encoded body and its words, saved together by
    /// `Note.edit(content:plainText:by:at:)` so search and previews never decode.
    public static func stored(_ text: AttributedString) -> (content: String, plainText: String) {
        (encode(text), plainText(text))
    }

    // MARK: - Reading

    /// The words only: picture characters removed. For search, previews and the connector.
    public static func plainText(_ text: AttributedString) -> String {
        String(text.characters).replacingOccurrences(of: String(attachmentCharacter), with: "")
    }

    /// The pictures the text shows, in order (a picture may appear more than once).
    public static func pictureIDs(in text: AttributedString) -> [UUID] {
        text.runs[\.picture].compactMap { value, _ in value }
    }

    // MARK: - Pictures

    /// A one-character run that shows the picture with `id`.
    public static func pictureAnchor(_ id: UUID) -> AttributedString {
        var anchor = AttributedString(String(attachmentCharacter))
        anchor.picture = id
        return anchor
    }

    /// The text with picture anchors pointed at new ids: pictures pasted from another note are
    /// copied onto this one (`Note.adoptPictures` in Core), and their anchors follow the copies.
    public static func replacingPictureIDs(_ copies: [UUID: UUID], in text: AttributedString) -> AttributedString {
        guard !copies.isEmpty else { return text }
        var result = text
        let anchors = result.runs[\.picture].compactMap { value, range in value.flatMap { copies[$0] }.map { (range, $0) } }
        for (range, copy) in anchors { result[range].picture = copy }
        return result
    }

    /// The text with every anchor for `id` removed (the picture was deleted).
    public static func removingPicture(_ id: UUID, from text: AttributedString) -> AttributedString {
        var result = text
        let ranges = result.runs[\.picture].compactMap { value, range in value == id ? range : nil }
        for range in ranges.reversed() { result.removeSubrange(range) }
        return result
    }
}
