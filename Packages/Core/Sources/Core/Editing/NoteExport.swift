//
//  NoteExport.swift
//  Core
//
//  From Helix 1's ExportService.swift (Phase 5, file 69, the parts the Share menu keeps):
//  what a shared or printed note is called, and its plain text. Decision (Joseph, 2026-11-21):
//  Copy as Plain Text; share as a file in the note's own format (rich text as RTF, or RTFD with
//  pictures; Markdown as .md) or as plain text; Print… (which saves a real PDF). Changes from
//  Helix:
//  - The title is added above the text only when the text doesn't already start with it (a
//    title that follows the first line would otherwise appear twice). Helix always added it,
//    and its Markdown export also added a metadata block of English labels.
//  - Filenames keep everything but the characters macOS can't have in a name ("/" and ":");
//    Helix replaced a longer list with underscores.
//  Dropped: JSON and HTML export, and Helix's "PDF", which was the Markdown text typeset in
//  12-point type rather than the formatted note.
//

import Foundation

public nonisolated enum NoteExport {

    /// The name of a shared file (without its extension): the title, or "Untitled Note".
    public static func filename(forTitle title: String) -> String {
        let cleaned = title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let name = cleaned.isEmpty ? String(localized: "Untitled Note", bundle: .module) : cleaned
        return String(name.prefix(200))
    }

    /// Whether the title has to go above the text: it isn't blank and the text's first line
    /// with words isn't already the title.
    public static func needsTitleLine(title: String, text: String) -> Bool {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return false }
        return NoteTitle.fromFirstLine(of: text) != title
    }

    /// A Markdown note's file: a `# Title` line when needed, then its Markdown.
    public static func markdown(title: String, text: String) -> String {
        needsTitleLine(title: title, text: text)
            ? "# " + title.trimmingCharacters(in: .whitespacesAndNewlines) + "\n\n" + text
            : text
    }

    /// The note as plain text: its title line when needed, then its words.
    public static func plainText(title: String, text: String) -> String {
        needsTitleLine(title: title, text: text)
            ? title.trimmingCharacters(in: .whitespacesAndNewlines) + "\n\n" + text
            : text
    }
}
