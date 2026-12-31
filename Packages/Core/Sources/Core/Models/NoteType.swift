//
//  NoteType.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 13). Changes from Helix:
//  - Three types instead of five (Meeting and Update are dropped; Daily is a Note with a
//    `dailyKey`, not a type). The importer maps Helix's types once: Compose and Meeting →
//    compose, Brainstorm → brainstorm, Update and Daily → note.
//  - Stored names match the case names. No decoding of old names: NorthTrace has no old data.
//  - Labels are translatable. `templateContent` (used nowhere in Helix, and its Daily template
//    was a leftover bookmark template) is gone; templates arrive with the editor in Phase 5.
//

import Foundation

/// The kind of note, which decides its format: rich text (RTF) or Markdown.
public nonisolated enum NoteType: String, Codable, CaseIterable, Identifiable, Sendable {
    // Raw values are stored. Never rename them; NoteTypeTests locks them.

    /// Rich-text writing (stored as RTF). The default.
    case compose
    /// Markdown, for ideas and lists.
    case brainstorm
    /// Plain Markdown note. Daily notes are this type.
    case note

    public static let defaultType = NoteType.compose

    public var id: String { rawValue }

    /// Name shown in pickers and menus.
    public var displayName: String {
        switch self {
        case .compose:    String(localized: "Compose", bundle: .module)
        case .brainstorm: String(localized: "Brainstorm", bundle: .module)
        case .note:       String(localized: "Note", bundle: .module)
        }
    }

    /// Shown under the name in the type picker, so people know which format they're choosing.
    public var formatHint: String {
        isMarkdown
            ? String(localized: "Markdown", bundle: .module)
            : String(localized: "Rich text", bundle: .module)
    }

    /// `true` when the body is stored as Markdown text; `false` for RTF. The editor routes on it.
    public var isMarkdown: Bool {
        switch self {
        case .compose:            false
        case .brainstorm, .note:  true
        }
    }

    /// SF Symbol for the type.
    public var icon: String {
        switch self {
        case .compose:    "text.rectangle.page"
        case .brainstorm: "brain.filled.head.profile"
        case .note:       "text.pad.header"
        }
    }
}
