#if os(macOS)
import AppKit
import Foundation
import Testing
@testable import Editor

struct HelixRichTextTests {

    /// RTF the way Helix wrote it: a large title, body text with a bold word and a picture marker.
    private func helixRTF(picture: UUID) throws -> String {
        let body = NSFont.systemFont(ofSize: 13)
        let text = NSMutableAttributedString(string: "Launch plan\n", attributes: [.font: NSFont.boldSystemFont(ofSize: 24)])
        text.append(NSAttributedString(string: "Ship the ", attributes: [.font: body]))
        text.append(NSAttributedString(string: "beta", attributes: [.font: NSFont.boldSystemFont(ofSize: 13)]))
        text.append(NSAttributedString(string: " soon [helix-image:\(picture.uuidString)] done", attributes: [.font: body]))
        let data = try text.data(from: NSRange(location: 0, length: text.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
        return try #require(String(data: data, encoding: .utf8))
    }

    @Test func helixRichTextBecomesMeaning() throws {
        let picture = UUID()
        // "beta" starts at UTF-16 offset 21 in the decoded text.
        let stored = try #require(HelixRichText.storedBody(rtf: try helixRTF(picture: picture), comments: [(21, 4, "Which build?")]))
        let body = NoteBodyCodec.decode(stored.content)
        // The words come with the body, the same as the codec reads them.
        #expect(stored.plainText == NoteBodyCodec.plainText(body))

        let title = try #require(body.range(of: "Launch plan"))
        #expect(NoteBlockStyle(body[title].presentationIntent) == .title)
        // The title's bold is its style, not formatting.
        #expect(body[title].inlinePresentationIntent == nil)
        let beta = try #require(body.range(of: "beta"))
        #expect(body[beta].inlinePresentationIntent == .stronglyEmphasized)
        #expect(body[beta].comment == "Which build?")
        #expect(NoteBlockStyle(body[beta].presentationIntent) == .body)
        #expect(NoteBodyCodec.pictureIDs(in: body) == [picture])
        #expect(NoteBodyCodec.plainText(body) == "Launch plan\nShip the beta soon  done")
    }

    /// Helix's rich-text tables become lines, cells separated by " | " (tables live in Markdown notes).
    @Test func aHelixTableBecomesLines() throws {
        let table = NSTextTable()
        table.numberOfColumns = 2
        let text = NSMutableAttributedString(string: "Before\n")
        for (row, cells) in [["Item", "Cost"], ["Paint", "12"]].enumerated() {
            for (column, words) in cells.enumerated() {
                let block = NSTextTableBlock(table: table, startingRow: row, rowSpan: 1, startingColumn: column, columnSpan: 1)
                let style = NSMutableParagraphStyle()
                style.textBlocks = [block]
                text.append(NSAttributedString(string: words + "\n", attributes: [.paragraphStyle: style, .font: NSFont.systemFont(ofSize: 14)]))
            }
        }
        text.append(NSAttributedString(string: "After"))
        let data = try text.data(from: NSRange(location: 0, length: text.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
        let rtf = try #require(String(data: data, encoding: .utf8))

        let stored = try #require(HelixRichText.storedBody(rtf: rtf, comments: []))
        #expect(stored.plainText == "Before\nItem | Cost\nPaint | 12\nAfter")
    }

    @Test func textThatIsntRTFIsRefused() {
        #expect(HelixRichText.storedBody(rtf: "", comments: []) == nil)
    }

    @Test func aCommentPastTheEndIsLeftOut() throws {
        let stored = try #require(HelixRichText.storedBody(rtf: try helixRTF(picture: UUID()), comments: [(500, 3, "Lost")]))
        #expect(!NoteBodyCodec.decode(stored.content).runs.contains { $0.comment != nil })
    }

    /// Every Compose note in the newest real archive on this Mac converts, keeping its words
    /// and its pictures. Personal data: read from ~/Desktop/Helix_Backups, never the repo.
    @Test(.enabled(if: HelixRichTextTests.realArchive() != nil, "No Helix archive on this Mac"))
    func everyRealComposeNoteConverts() throws {
        let notes = try #require(Self.realArchive())
        for note in notes {
            let content = note.content
            let rtf = content.components(separatedBy: "\nHELIX_COMMENTS:")[0]
            guard rtf.hasPrefix("{\\rtf") else { continue }
            let stored = try #require(HelixRichText.storedBody(rtf: rtf, comments: []), "\(note.title) didn't convert")
            let body = NoteBodyCodec.decode(stored.content)
            #expect(stored.plainText == NoteBodyCodec.plainText(body))
            let markers = rtf.matches(of: /helix-image:([0-9A-Fa-f-]{36})/).count
            #expect(NoteBodyCodec.pictureIDs(in: body).count == markers, "\(note.title) lost a picture")
            #expect(!NoteBodyCodec.plainText(body).contains("[helix-image:"), "\(note.title) kept a marker")
            #expect(!NoteBodyCodec.plainText(body).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || markers > 0)
        }
    }

    nonisolated static func realArchive() -> [(title: String, content: String)]? {
        let folder = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Desktop/Helix_Backups")
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey]),
              let newest = files.filter({ $0.pathExtension == "helix" }).max(by: { lhs, rhs in
                  let date = { (url: URL) in (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
                  return date(lhs) < date(rhs)
              }),
              let data = try? Data(contentsOf: newest),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let notes = json["notes"] as? [[String: Any]]
        else { return nil }
        return notes.compactMap { note in
            guard let title = note["noteTitle"] as? String, let content = note["content"] as? String else { return nil }
            return (title, content)
        }
    }
}
#endif
