//
//  MarkdownTable.swift
//  Editor
//
//  Ported from Helix 1's NoteTableInsertion.swift and InsertTableSheet.swift (Phase 5, file 61).
//  Tables live in Markdown notes ("| a | b |"), drawn as real tables by the Markdown reader and
//  preview (decision 2026-11-20): TextKit 2, the Mac editor's engine, can't draw NSTextTable,
//  and a text view that meets one falls back to TextKit 1. Compose notes have no Insert Table;
//  rich-text tables may come later as their own spike. Changes from Helix:
//  - The table is Markdown text, readable anywhere (the phone, export, the connector), not an
//    NSTextTable with hard-coded white text, borders and backgrounds, which vanished in light
//    themes.
//  - Markdown tables always have a header row; Helix's "Header row" switch only tinted it.
//  - The sheet itself moves to the Markdown editor's toolbar (file 72).
//

import Foundation

public nonisolated enum MarkdownTable {

    /// The sizes the Insert Table sheet offers (Helix's limits).
    public static let rowRange = 1...20
    public static let columnRange = 2...8

    /// An empty Markdown table: a header row, the separator, then `rows` body rows of
    /// `columns` cells, with an optional title line above it. Sizes outside the sheet's ranges
    /// are clamped. Ends with a line break, so typing continues below the table.
    public static func make(rows: Int, columns: Int, title: String = "") -> String {
        let rowCount = min(max(rows, rowRange.lowerBound), rowRange.upperBound)
        let columnCount = min(max(columns, columnRange.lowerBound), columnRange.upperBound)
        let empty = "|" + String(repeating: "     |", count: columnCount)
        let separator = "|" + String(repeating: " --- |", count: columnCount)
        var lines: [String] = []
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { lines += ["**\(trimmed)**", ""] }
        lines += [empty, separator] + Array(repeating: empty, count: rowCount)
        return lines.joined(separator: "\n") + "\n"
    }

    /// The text to insert at a Markdown editor's caret: the table on lines of its own (a line
    /// break first when the caret isn't at the start of a line).
    public static func insertion(_ table: String, after textBeforeCaret: String) -> String {
        guard let last = textBeforeCaret.last, last != "\n" else { return table }
        return "\n" + table
    }
}
