import Foundation
import Testing
@testable import Editor

struct MarkdownTableTests {

    @Test func aTableHasAHeaderASeparatorAndItsRows() {
        let table = MarkdownTable.make(rows: 2, columns: 3)
        let lines = table.components(separatedBy: "\n")
        #expect(lines.count == 5)   // header, separator, 2 rows, then the closing line break
        #expect(lines[0] == "|     |     |     |")
        #expect(lines[1] == "| --- | --- | --- |")
        #expect(lines[2] == lines[0] && lines[3] == lines[0])
        #expect(lines[4].isEmpty)
    }

    @Test func aTitleGoesAboveTheTable() {
        let table = MarkdownTable.make(rows: 1, columns: 2, title: "  Budget  ")
        #expect(table.hasPrefix("**Budget**\n\n|"))
    }

    @Test func sizesAreKeptToTheSheetsLimits() {
        let tooSmall = MarkdownTable.make(rows: 0, columns: 1).components(separatedBy: "\n")
        #expect(tooSmall[0] == "|     |     |")          // 2 columns at least
        #expect(tooSmall.count == 4)                       // 1 row at least
        let tooBig = MarkdownTable.make(rows: 50, columns: 20).components(separatedBy: "\n")
        #expect(tooBig.count == 2 + 20 + 1)
        #expect(tooBig[0].filter { $0 == "|" }.count == 9) // 8 columns at most
    }

    @Test func theTableStartsOnItsOwnLine() {
        let table = MarkdownTable.make(rows: 1, columns: 2)
        #expect(MarkdownTable.insertion(table, after: "Notes:") == "\n" + table)
        #expect(MarkdownTable.insertion(table, after: "Notes:\n") == table)
        #expect(MarkdownTable.insertion(table, after: "") == table)
    }
}
