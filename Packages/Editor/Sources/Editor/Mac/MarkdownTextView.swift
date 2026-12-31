//
//  MarkdownTextView.swift
//  Editor
//
//  Ported from Helix 1's MarkdownTextEditorView.swift (Phase 5, file 71; split): the Markdown
//  editor on the Mac, for Markdown notes (Brainstorm, Note) and, in Phase 8, the Dev screens'
//  sections. The text stays plain Markdown; the editor styles it as it's typed (decision
//  C7CC4A61). The coordinator is MarkdownTextView+Coordinator.swift. Changes from Helix:
//  - TextKit 2 (Helix used TextKit 1's layout manager) and fonts from the system text styles
//    (Helix fixed 15-point text and 30 / 24 / 20-point headings).
//  - The binding fix is kept (Helix issue 495CFC70): the coordinator takes the new binding on
//    every update, so an editor reused for another item types into the item on screen.
//  - `[[` suggestions write a link by id (`MarkdownEditing.completeTypedLink`) and use the rich
//    editor's suggestion list; a click on a NorthTrace link opens it through `openLink`.
//    Helix wrote `[[Title]]` and posted a notification with the title in `userInfo`.
//  - Return carries a list on (`MarkdownEditing.returnKey`).
//  - The note screen's formatting toolbar drives it through `NoteEditorController`, as it does
//    the rich editor: each command is a Markdown edit (`MarkdownFormatter`, file 72).
//  - `GrowingMarkdownTextView` grows with its text between a minimum and maximum height, for
//    the Dev sections (Helix's `GrowingMarkdownEditor`).
//

#if os(macOS)
import AppKit
import SwiftUI

public struct MarkdownTextView: NSViewRepresentable {
    @Binding var text: String
    /// The toolbar's handle on this editor (file 72); `nil` for a section with no toolbar.
    let controller: NoteEditorController?
    let openLink: (URL) -> Bool
    let suggestNotes: (String) -> [NoteLinkSuggestion]
    let onHeightChange: ((CGFloat) -> Void)?

    /// - Parameters:
    ///   - openLink: opens a NorthTrace link (`northtrace://…`); return `false` to let the
    ///     browser open it.
    ///   - suggestNotes: the notes to offer after `[[`, for what's typed after it.
    ///   - onHeightChange: the height the text needs, for an editor that grows with its text.
    public init(text: Binding<String>, controller: NoteEditorController? = nil,
                openLink: @escaping (URL) -> Bool = { _ in false },
                suggestNotes: @escaping (String) -> [NoteLinkSuggestion] = { _ in [] },
                onHeightChange: ((CGFloat) -> Void)? = nil) {
        _text = text
        self.controller = controller
        self.openLink = openLink
        self.suggestNotes = suggestNotes
        self.onHeightChange = onHeightChange
    }

    public func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    public func makeNSView(context: Context) -> NSScrollView {
        let textView = NSTextView(usingTextLayoutManager: true)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false
        scrollView.documentView = textView
        Self.configure(textView, coordinator: context.coordinator)
        context.coordinator.load(text, into: textView)
        return scrollView
    }

    public func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        // Every update brings the binding for the item on screen (Helix issue 495CFC70).
        coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView else { return }
        coordinator.attach(to: textView)
        textView.isEditable = context.environment.isEnabled
        // Reload only for a change made elsewhere, not our own edit coming back.
        if text != coordinator.lastText {
            coordinator.load(text, into: textView)
        }
    }

    /// Sets up a text view as a Markdown editor (shared with the tests, so they check the real
    /// setup).
    static func configure(_ textView: NSTextView, coordinator: Coordinator) {
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 16, height: 16)
        textView.font = MarkdownTextView.bodyFont
        textView.delegate = coordinator
        // The storage reports every change to the characters, Undo and Redo included.
        textView.textStorage?.delegate = coordinator
        coordinator.attach(to: textView)
    }

    static var bodyFont: NSFont { NoteTextConverter.font(for: .body, inline: []) }
}

/// A Markdown editor that grows with its text between `minHeight` and `maxHeight` (it scrolls
/// past that), for a section of a longer screen.
public struct GrowingMarkdownTextView: View {
    @Binding var text: String
    let minHeight: CGFloat
    let maxHeight: CGFloat
    let openLink: (URL) -> Bool
    let suggestNotes: (String) -> [NoteLinkSuggestion]

    @State private var height: CGFloat

    public init(text: Binding<String>, minHeight: CGFloat, maxHeight: CGFloat,
                openLink: @escaping (URL) -> Bool = { _ in false },
                suggestNotes: @escaping (String) -> [NoteLinkSuggestion] = { _ in [] }) {
        _text = text
        self.minHeight = minHeight
        self.maxHeight = maxHeight
        self.openLink = openLink
        self.suggestNotes = suggestNotes
        _height = State(initialValue: minHeight)
    }

    public var body: some View {
        MarkdownTextView(text: $text, openLink: openLink, suggestNotes: suggestNotes) { needed in
            let clamped = min(max(needed, minHeight), maxHeight)
            if abs(clamped - height) >= 1 { height = clamped }
        }
        .frame(height: height)
    }
}
#endif
