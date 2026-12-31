//
//  HelixNoteText.swift
//  Core
//
//  Phase 3: reading the text Helix 1 stored in notes and capture tasks. Helix kept data inside
//  the text (Gains #126, #128, #129): comments as a JSON block after the body, pictures as
//  `[helix-image:UUID]` markers, a capture's kind and photos as marker lines. This takes them
//  out once, at import. Pure and tested; the rich-text (RTF) part is converted by the app's
//  `HelixImporter.RichTextConverter`, because RTF needs AppKit.
//

import Foundation

public nonisolated enum HelixNoteText {

    /// A Helix comment: the text it's on, as a UTF-16 range of the note body.
    public struct Comment: Decodable, Equatable, Sendable {
        public let location: Int
        public let length: Int
        public let text: String

        public init(location: Int, length: Int, text: String) {
            self.location = location
            self.length = length
            self.text = text
        }
    }

    static let commentsSeparator = "\nHELIX_COMMENTS:"

    /// The note body and its comments (Helix appended them as JSON after the body).
    public static func splitComments(_ content: String) -> (body: String, comments: [Comment]) {
        guard let range = content.range(of: commentsSeparator) else { return (content, []) }
        let body = String(content[..<range.lowerBound])
        let json = Data(content[range.upperBound...].utf8)
        let comments = (try? JSONDecoder().decode([Comment].self, from: json)) ?? []
        return (body, comments)
    }

    // MARK: - Pictures

    nonisolated(unsafe) private static let markerPattern = /\[helix-image:([0-9A-Fa-f-]{36})\]/

    /// The picture ids named by markers in `text`, in order.
    public static func pictureIDs(in text: String) -> [UUID] {
        text.matches(of: markerPattern).compactMap { UUID(uuidString: String($0.1)) }
    }

    /// The link a Markdown note uses for a picture: by id, never by file name or position.
    public static func markdownPicture(_ id: UUID) -> String {
        "![](northtrace://picture/\(id.uuidString))"
    }

    // MARK: - Markdown notes

    /// A Markdown note's text for NorthTrace: picture markers become picture links, and any
    /// comments move into a "Comments" section at the end (Markdown notes have no comment
    /// layer, and nothing is dropped).
    public static func markdown(from content: String) -> String {
        let (body, comments) = splitComments(content)
        var text = body.replacing(markerPattern) { match in
            UUID(uuidString: String(match.1)).map(markdownPicture) ?? String(match.0)
        }
        guard !comments.isEmpty else { return text }
        let source = body as NSString
        let lines = comments.map { comment -> String in
            let range = NSRange(location: comment.location, length: comment.length)
            let quoted = NSMaxRange(range) <= source.length && range.length > 0
                ? source.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines) : ""
            return quoted.isEmpty ? "- \(comment.text)" : "- “\(quoted)”: \(comment.text)"
        }
        let heading = String(localized: "Comments", bundle: .module, comment: "Section added at the end of an imported Markdown note to keep its Helix comments")
        text += "\n\n## \(heading)\n\n" + lines.joined(separator: "\n")
        return text
    }

    // MARK: - Capture tasks

    /// A capture's text: its title, then its notes without Helix's marker lines (kind, photo
    /// files and `helix://` back-links).
    public static func captureText(title: String, notes: String?) -> String {
        let kept = (notes ?? "")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                return !trimmed.hasPrefix("helix-capture-kind://")
                    && !trimmed.hasPrefix("helix-capture-file://")
                    && !trimmed.hasPrefix("helix://")
            }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return kept.isEmpty ? title : "\(title)\n\(kept)"
    }
}
