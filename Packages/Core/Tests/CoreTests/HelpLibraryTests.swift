import Foundation
import Testing
@testable import Core

/// The in-app help (file 110): the Markdown reader, the README's table, search, and the
/// bundled pages themselves.
struct HelpDocumentTests {

    @Test func headingsParagraphsAndListsAreRead() {
        let document = HelpDocument(markdown: """
            # Tasks

            Tasks are things to do.
            They have due dates.

            ## Lists

            - **All Tasks**: everything,
              done or not.
            - Upcoming
            1. Choose Settings.
            2. Click **Reminders**.
            After the list.
            """)
        #expect(document.title == "Tasks")
        #expect(document.blocks == [
            .paragraph("Tasks are things to do. They have due dates."),
            .heading(level: 2, text: "Lists"),
            .bullets(["**All Tasks**: everything, done or not.", "Upcoming"]),
            .numbered(["Choose Settings.", "Click **Reminders**."]),
            .paragraph("After the list."),
        ])
    }

    @Test func plainTextDropsMarksForSearch() {
        let document = HelpDocument(markdown: "# Notes\n\nPress **⌘K** to use `[[` links.")
        #expect(document.plainText == "Notes\nPress ⌘K to use [[ links.")
    }

    @Test func aPageWithoutATitleOrWithOddLinesLosesNothing() {
        let document = HelpDocument(markdown: "####### Not a heading\n#NoSpace")
        #expect(document.title.isEmpty)
        #expect(document.blocks == [.paragraph("####### Not a heading #NoSpace")])
    }
}

struct HelpLibraryTests {

    @Test func theReadmeTableGivesOrderAndSummaries() {
        let rows = HelpLibrary.indexRows(in: """
            | File | Covers |
            |---|---|
            | [notes.md](notes.md) | Notes: writing |
            | [tasks.md](tasks.md) | Tasks |
            | [elsewhere](../plans/x.md) | Not a page |
            """)
        #expect(rows.map(\.file) == ["notes.md", "tasks.md"])
        #expect(rows.map(\.summary) == ["Notes: writing", "Tasks"])
    }

    @Test func linksFindTheirPage() throws {
        let library = HelpLibrary.bundled
        #expect(library.topic(forLink: "notes.md")?.id == "notes")
        #expect(library.topic(forLink: "notes.md#pictures")?.id == "notes")
        #expect(library.topic(forLink: "https://apple.com") == nil)
        #expect(library.topic(forLink: "northtrace://note/1") == nil)
    }

    @Test func searchIgnoresCapitalsAccentsAndOrder() throws {
        let library = HelpLibrary(topics: [
            HelpTopic(id: "a", summary: "", document: HelpDocument(markdown: "# Today\n\nThe café list.")),
            HelpTopic(id: "b", summary: "", document: HelpDocument(markdown: "# Cafe\n\nToday's list.")),
            HelpTopic(id: "c", summary: "", document: HelpDocument(markdown: "# Trash")),
        ])
        #expect(library.matching("").map(\.id) == ["a", "b", "c"])
        // Both pages have both words; the one with "cafe" in its title comes first.
        #expect(library.matching("LIST cafe").map(\.id) == ["b", "a"])
        #expect(library.matching("trash today").isEmpty)
    }

    // MARK: - The bundled pages

    @Test func everyPageIsInTheReadmeAndEveryRowHasAPage() throws {
        let folder = try #require(HelpLibrary.bundledFolder)
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))
            .filter { $0.hasSuffix(".md") && $0 != HelpLibrary.indexFile }
        let index = try String(contentsOf: folder.appending(path: HelpLibrary.indexFile), encoding: .utf8)
        let listed = HelpLibrary.indexRows(in: index).map(\.file)

        #expect(Set(files) == Set(listed), "Help/README.md's table and the page files must match")
        #expect(listed.count == Set(listed).count, "A page is listed twice")
        #expect(HelpLibrary.bundled.topics.count == listed.count)
    }

    @Test func everyBundledPageHasATitleAndWords() {
        #expect(!HelpLibrary.bundled.topics.isEmpty, "The Help folder wasn't bundled")
        for topic in HelpLibrary.bundled.topics {
            #expect(!topic.document.title.isEmpty, "\(topic.id).md has no # title")
            #expect(!topic.document.blocks.isEmpty, "\(topic.id).md is empty")
            #expect(!topic.summary.isEmpty, "\(topic.id).md has no summary in the README")
        }
    }

    @Test func everyLinkBetweenPagesLeadsSomewhere() throws {
        let library = HelpLibrary.bundled
        let link = /\]\(([^)]+\.md)(#[^)]*)?\)/
        for topic in library.topics {
            for block in topic.document.blocks {
                let text: String = switch block {
                case .heading(_, let text), .paragraph(let text): text
                case .bullets(let items), .numbered(let items): items.joined(separator: " ")
                }
                for match in text.matches(of: link) {
                    #expect(library.topic(forLink: String(match.1)) != nil,
                            "\(topic.id).md links to \(match.1), which isn't a page")
                }
            }
        }
    }
}
