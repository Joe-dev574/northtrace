//
//  NoteBodyEdits.swift
//  Editor
//
//  Changes made to a rich-text note's body from outside its editor: the connector's
//  append_to_note and update_note (Phase 9, file 103), from the `NoteText` helper at the end of
//  Helix 1's Services/HelixConnectorNoteTools.swift. Changes from Helix:
//  - The body is NorthTrace's semantic `AttributedString` (NoteBodyCodec), so appending keeps
//    every picture anchor and all formatting by construction; Helix re-encoded RTF with a fixed
//    14 pt font.
//  - What a whole-text replace would lose is read from meaning (headings, lists, bold, links,
//    highlights, comments…), never guessed from font sizes and colour saturation as Helix did.
//  - Returned as facts (`Formatting`) that the connector words.
//

import Foundation

public nonisolated enum NoteBodyEdits {

    /// A kind of formatting a rich-text body has, in the order it's listed.
    public enum Formatting: String, CaseIterable, Sendable {
        case headings, lists, checklists, quotes, codeBlocks
        case bold, italic, code, strikethrough, underline
        case links, highlights, comments
    }

    /// The body as stored, with `text` added after it as new plain paragraphs. The last line
    /// keeps its own style; the new lines are Body text. Pictures and formatting are untouched.
    public static func appending(_ text: String, to stored: String) -> (content: String, plainText: String) {
        var body = NoteBodyCodec.decode(stored)
        while body.characters.last == "\n" {
            body.removeSubrange(body.index(beforeCharacter: body.endIndex)..<body.endIndex)
        }
        let addition = text.trimmingCharacters(in: .newlines)
        if !body.characters.isEmpty, !addition.isEmpty {
            // The newline ends the last line, so it carries that line's paragraph attributes.
            var newline = AttributedString("\n")
            if let last = body.runs.last {
                newline.presentationIntent = last.presentationIntent
                newline.checklist = last.checklist
            }
            body += newline
        }
        body += AttributedString(addition)
        return NoteBodyCodec.stored(body)
    }

    /// The body for `text` as plain paragraphs (what a whole-text replace writes).
    public static func plain(_ text: String) -> (content: String, plainText: String) {
        NoteBodyCodec.stored(AttributedString(text))
    }

    /// A new body from plain `text` followed by each picture on a line of its own, in order
    /// (Phase 10b): a sorted capture's note, whose photos must show in the text, not only in
    /// the inspector. Empty text gives just the pictures.
    public static func plain(_ text: String, pictures: [UUID]) -> (content: String, plainText: String) {
        var body = AttributedString(text.trimmingCharacters(in: .whitespacesAndNewlines))
        for id in pictures {
            if !body.characters.isEmpty { body += AttributedString("\n") }
            body += NoteBodyCodec.pictureAnchor(id)
        }
        return NoteBodyCodec.stored(body)
    }

    /// The formatting a whole-text replace would remove. Formatting on blank text alone isn't
    /// visible, so it doesn't count.
    public static func formatting(in stored: String) -> [Formatting] {
        let body = NoteBodyCodec.decode(stored)
        var found = Set<Formatting>()
        for run in body.runs {
            let piece = String(body[run.range].characters)
            guard !piece.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            if run.checklist != nil { found.insert(.checklists) }
            for component in run.presentationIntent?.components ?? [] {
                switch component.kind {
                case .header: found.insert(.headings)
                case .orderedList, .unorderedList, .listItem: if run.checklist == nil { found.insert(.lists) }
                case .blockQuote: found.insert(.quotes)
                case .codeBlock: found.insert(.codeBlocks)
                default: break
                }
            }
            if let inline = run.inlinePresentationIntent {
                if inline.contains(.stronglyEmphasized) { found.insert(.bold) }
                if inline.contains(.emphasized) { found.insert(.italic) }
                if inline.contains(.code) { found.insert(.code) }
                if inline.contains(.strikethrough) { found.insert(.strikethrough) }
            }
            if run.underline == true { found.insert(.underline) }
            if run.link != nil { found.insert(.links) }
            if run.highlight != nil { found.insert(.highlights) }
            if run.comment != nil { found.insert(.comments) }
        }
        return Formatting.allCases.filter(found.contains)
    }

    /// How many picture anchors the body holds.
    public static func pictureCount(in stored: String) -> Int {
        NoteBodyCodec.pictureIDs(in: NoteBodyCodec.decode(stored)).count
    }
}
