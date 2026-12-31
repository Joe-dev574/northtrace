//
//  MarkdownTextView+Coordinator.swift
//  Editor
//
//  Ported from Helix 1's MarkdownTextEditorView.swift (Phase 5, file 71; split): what the
//  Markdown editor does as the person types: hands the text to the binding, styles it
//  (`MarkdownStyle`), carries lists on at Return, offers notes after `[[`, and opens links.
//  Changes from Helix:
//  - Styling is applied straight after each edit, inside the same change. Helix restyled the
//    whole text on the next turn of the run loop (`DispatchQueue.main.async`) after every key,
//    so each letter was drawn twice.
//  - The editor keeps its own undo history, cleared when the text is replaced from outside
//    (another item, another device's version), as in Helix.
//  - The suggestion list is the rich editor's (`NoteLinkSuggestionsView`); Helix had a second
//    copy of it in a text view subclass.
//

#if os(macOS)
import AppKit
import SwiftUI

extension MarkdownTextView {

    @MainActor
    public final class Coordinator: NSObject, NSTextViewDelegate, NSTextStorageDelegate, NoteEditing {
        var parent: MarkdownTextView
        weak var textView: NSTextView?
        /// The text last handed to or taken from the binding.
        private(set) var lastText = ""
        let undoHistory = UndoManager()
        private var popover: NSPopover?
        private var suggestions: SuggestionState?
        private var lastHeight: CGFloat = -1
        /// Set while the coordinator itself changes the text or its styling, so the storage's
        /// edits aren't taken for the person's.
        private var isUpdating = false
        /// A restyle waiting for an edit made outside typing (Undo, Redo) to finish.
        private var pendingRestyle: Task<Void, Never>?

        init(parent: MarkdownTextView) {
            self.parent = parent
        }

        /// Takes the text view, and offers this editor to the toolbar's controller.
        func attach(to textView: NSTextView) {
            self.textView = textView
            parent.controller?.attach(self)
        }

        /// Shows `text`, replacing what the editor holds (another item, or another device's
        /// version): its undo history no longer applies.
        func load(_ text: String, into textView: NSTextView) {
            lastText = text
            isUpdating = true
            textView.string = text
            isUpdating = false
            undoHistory.removeAllActions()
            restyle(textView)
        }

        public func undoManager(for view: NSTextView) -> UndoManager? { undoHistory }

        /// Every change to the characters, however it was made (typing, paste, Undo, Redo):
        /// the binding follows at once. NSTextView doesn't call `textDidChange` for Undo and
        /// Redo, so following the delegate alone would leave the item with the undone text.
        /// The styling waits until the edit is over (the storage can't be restyled mid-edit).
        public func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
                                range editedRange: NSRange, changeInLength delta: Int) {
            guard editedMask.contains(.editedCharacters), !isUpdating else { return }
            let text = textStorage.string
            guard text != lastText else { return }
            lastText = text
            parent.text = text
            pendingRestyle?.cancel()
            pendingRestyle = Task { [weak self] in
                guard !Task.isCancelled, let self, let textView = self.textView else { return }
                self.restyle(textView)
            }
        }

        public func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            pendingRestyle?.cancel()
            restyle(textView)
            updateSuggestions()
        }

        public func textViewDidChangeSelection(_ notification: Notification) {
            updateSuggestions()
            publishState()
        }

        // MARK: - The toolbar (NoteEditing)

        /// What's active at the caret, for the toolbar's buttons.
        private func publishState() {
            guard let controller = parent.controller, let textView else { return }
            let state = MarkdownFormatter.state(of: textView.string, selection: textView.selectedRange())
            if controller.formatting != state { controller.formatting = state }
        }

        func supports(_ command: NoteFormatCommand) -> Bool {
            MarkdownFormatter.supports(command)
        }

        /// Applies a toolbar or menu command as a Markdown edit, one undo step named after it.
        func perform(_ command: NoteFormatCommand) -> Bool {
            guard let textView,
                  let edit = MarkdownFormatter.apply(command, to: textView.string, selection: textView.selectedRange())
            else { return false }
            show(edit, in: textView)
            if let name = NoteTextView.Coordinator.actionName(for: command) { undoHistory.setActionName(name) }
            textView.window?.makeFirstResponder(textView)
            return true
        }

        /// Edits built on rich text (comments, links with a label, pictures) don't apply to
        /// Markdown: its links and pictures are typed or attached, never attributes.
        func apply(named action: String, _ edit: (AttributedString, Range<AttributedString.Index>) -> NoteEdit?) {}

        private func show(_ edit: MarkdownEdit, in textView: NSTextView) {
            replaceAll(with: edit.text, in: textView)
            textView.setSelectedRange(edit.selection)
            publishState()
        }

        // MARK: - Styling

        /// Styles the whole text from its Markdown: fonts from the system text styles, the
        /// marks faint, links as links.
        func restyle(_ textView: NSTextView) {
            guard let storage = textView.textStorage else { return }
            let all = NSRange(location: 0, length: storage.length)
            let body = MarkdownTextView.bodyFont
            isUpdating = true
            defer { isUpdating = false }
            storage.beginEditing()
            storage.setAttributes([.font: body, .foregroundColor: NSColor.labelColor], range: all)
            for span in MarkdownStyle.spans(in: storage.string) where NSMaxRange(span.range) <= all.length {
                switch span.kind {
                case .heading(let level):
                    let block: NoteBlockStyle = level == 1 ? .title : level == 2 ? .heading : .subheading
                    storage.addAttribute(.font, value: NoteTextConverter.font(for: block, inline: []), range: span.range)
                case .bold:
                    storage.addAttribute(.font, value: font(at: span.range, in: storage, adding: .boldFontMask), range: span.range)
                case .italic:
                    storage.addAttribute(.font, value: font(at: span.range, in: storage, adding: .italicFontMask), range: span.range)
                case .strikethrough:
                    storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: span.range)
                case .code:
                    storage.addAttribute(.font, value: NoteTextConverter.font(for: .codeBlock, inline: []), range: span.range)
                case .quote:
                    storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: span.range)
                case .link(let url):
                    storage.addAttributes([.link: url, .foregroundColor: NSColor.linkColor], range: span.range)
                case .mark:
                    storage.addAttribute(.foregroundColor, value: NSColor.tertiaryLabelColor, range: span.range)
                case .done:
                    storage.addAttributes([.foregroundColor: NSColor.secondaryLabelColor,
                                           .strikethroughStyle: NSUnderlineStyle.single.rawValue], range: span.range)
                }
            }
            storage.endEditing()
            textView.typingAttributes = [.font: body, .foregroundColor: NSColor.labelColor]
            publishHeight(of: textView)
        }

        private func font(at range: NSRange, in storage: NSTextStorage, adding trait: NSFontTraitMask) -> NSFont {
            let current = storage.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont ?? MarkdownTextView.bodyFont
            return NSFontManager.shared.convert(current, toHaveTrait: trait)
        }

        /// Tells a growing editor how tall its text is now. Reported after the current update,
        /// because restyling also runs inside SwiftUI's view update (`updateNSView`), and the
        /// growing editor keeps the height in `@State`: setting it there is "Modifying state during
        /// view update" (Joseph saw it on the issue and decision screens, file 89).
        private func publishHeight(of textView: NSTextView) {
            guard let report = parent.onHeightChange, let layout = textView.textLayoutManager else { return }
            layout.ensureLayout(for: layout.documentRange)
            let height = ceil(layout.usageBoundsForTextContainer.height + textView.textContainerInset.height * 2)
            guard abs(height - lastHeight) >= 1 else { return }
            lastHeight = height
            Task { @MainActor in report(height) }
        }

        // MARK: - Return, suggestion keys and links

        public func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if handleSuggestionCommand(commandSelector) { return true }
            guard commandSelector == #selector(NSResponder.insertNewline(_:)),
                  let caret = characterOffset(of: textView.selectedRange()),
                  textView.selectedRange().length == 0,
                  let result = MarkdownEditing.returnKey(in: textView.string, caret: caret) else { return false }
            replaceAll(with: result.text, in: textView)
            select(caret: result.caret, in: textView)
            return true
        }

        public func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            let url = (link as? URL) ?? (link as? String).flatMap(URL.init(string:))
            guard let url, url.scheme == "northtrace" else { return false }   // web links: the browser
            return parent.openLink(url)
        }

        /// Changes the text to `text` through the text view, as if typed: only the part that
        /// differs is replaced (`insertText`), so it's one undo step that Undo reverses with the
        /// binding told, as typing is. (Replacing the whole text skipped the delegate on Undo.)
        private func replaceAll(with text: String, in textView: NSTextView) {
            let old = Array(textView.string.utf16), new = Array(text.utf16)
            var prefix = 0
            while prefix < old.count, prefix < new.count, old[prefix] == new[prefix] { prefix += 1 }
            var suffix = 0
            while suffix < old.count - prefix, suffix < new.count - prefix,
                  old[old.count - 1 - suffix] == new[new.count - 1 - suffix] { suffix += 1 }
            let replaced = NSRange(location: prefix, length: old.count - prefix - suffix)
            let inserted = String(decoding: new[prefix..<(new.count - suffix)], as: UTF16.self)
            textView.insertText(inserted, replacementRange: replaced)
        }

        /// Puts the caret at a character offset (the rules count characters).
        private func select(caret: Int, in textView: NSTextView) {
            let text = textView.string
            let index = text.index(text.startIndex, offsetBy: min(caret, text.count))
            textView.setSelectedRange(NSRange(index..<index, in: text))
        }

        /// A selection's start as a character offset (the rules count characters, the text view
        /// UTF-16 units).
        private func characterOffset(of range: NSRange) -> Int? {
            guard let textView, let swiftRange = Range(range, in: textView.string) else { return nil }
            return textView.string.distance(from: textView.string.startIndex, to: swiftRange.lowerBound)
        }

        // MARK: - `[[` suggestions

        private func updateSuggestions() {
            guard let textView, textView.selectedRange().length == 0,
                  let caret = characterOffset(of: textView.selectedRange()),
                  let typed = NoteLinks.typedLinkQuery(in: textView.string, caret: caret) else { return closeSuggestions() }
            let found = parent.suggestNotes(typed.query)
            guard !found.isEmpty else { return closeSuggestions() }
            let selected = suggestions.map { min($0.selected, found.count - 1) } ?? 0
            suggestions = SuggestionState(query: typed.range, notes: found, selected: selected)
            showSuggestions()
        }

        private func showSuggestions() {
            guard let suggestions, let textView, textView.window != nil else { return }
            let view = NoteLinkSuggestionsView(suggestions: suggestions.notes, selected: suggestions.selected) { [weak self] note in
                self?.choose(note)
            }
            if let popover, popover.isShown {
                popover.contentViewController = NSHostingController(rootView: view)
                return
            }
            let caret = NSRange(location: max(textView.selectedRange().location - 1, 0), length: 1)
            let onScreen = textView.firstRect(forCharacterRange: caret, actualRange: nil)
            guard let window = textView.window else { return }
            let anchor = textView.convert(window.convertFromScreen(onScreen), from: nil)
            let popover = NSPopover()
            popover.behavior = .transient
            popover.contentViewController = NSHostingController(rootView: view)
            popover.show(relativeTo: anchor, of: textView, preferredEdge: .maxY)
            self.popover = popover
        }

        private func closeSuggestions() {
            guard suggestions != nil else { return }
            suggestions = nil
            popover?.close()
            popover = nil
        }

        private func choose(_ note: NoteLinkSuggestion) {
            guard let query = suggestions?.query, let textView else { return }
            closeSuggestions()
            let done = MarkdownEditing.completeTypedLink(query, with: note.url, title: note.title, in: textView.string)
            replaceAll(with: done.text, in: textView)
            select(caret: done.caret, in: textView)
        }

        /// Arrow keys, Return and Escape while the suggestions show; `true` when handled.
        private func handleSuggestionCommand(_ selector: Selector) -> Bool {
            guard var state = suggestions else { return false }
            switch selector {
            case #selector(NSResponder.moveUp(_:)):
                state.selected = (state.selected - 1 + state.notes.count) % state.notes.count
            case #selector(NSResponder.moveDown(_:)):
                state.selected = (state.selected + 1) % state.notes.count
            case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)):
                choose(state.notes[state.selected])
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                closeSuggestions()
                return true
            default:
                return false
            }
            suggestions = state
            showSuggestions()
            return true
        }
    }
}
#endif
