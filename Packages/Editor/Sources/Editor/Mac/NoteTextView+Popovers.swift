//
//  NoteTextView+Popovers.swift
//  Editor
//
//  Ported from HelixTextView in Helix 1's RichTextEditorView.swift (Phase 5, file 62b): the
//  editor's comment, link and `[[` popovers, its right-click menu, and checklist box clicks.
//  Every change goes through the stored text and the pure rules (NoteFormatter, NoteLinks,
//  NoteChecklist) as one named undo step. Changes from Helix:
//  - The editor asks for a link or a comment itself, in a popover at the selection, so the
//    toolbar and the menu only send commands.
//  - Choosing a `[[` suggestion makes a link to the note's id, labelled with its title; Helix
//    typed "[[Title]]" into the text.
//  - The menu's titles are translated, and it offers what NorthTrace stores: Apple Notes'
//    paragraph styles, real lists, palette highlights (no free colour panel).
//

#if os(macOS)
import AppKit
import Design
import SwiftUI

extension NoteTextView.Coordinator {

    // MARK: - Prompts

    /// Opens the popover a command needs. `nil` for commands that don't need one.
    func presentPrompt(for command: NoteFormatCommand) -> Bool? {
        switch command {
        case .comment: showCommentPopover(); return true
        case .insertLink: showLinkPopover(); return true
        case .insertNoteLink:
            guard let textView else { return false }
            textView.insertText("[[", replacementRange: textView.selectedRange())
            return true
        default: return nil
        }
    }

    private func present<Content: View>(_ content: Content, at range: NSRange, behavior: NSPopover.Behavior = .transient) {
        // A popover needs the editor on screen (in a window).
        guard let textView = textView as? NoteEditorTextView, textView.window != nil else { return }
        popover?.close()
        let popover = NSPopover()
        popover.behavior = behavior
        popover.contentViewController = NSHostingController(rootView: content)
        popover.show(relativeTo: textView.rect(for: range), of: textView, preferredEdge: .maxY)
        self.popover = popover
    }

    func closePopover() {
        popover?.close()
        popover = nil
        commentShown = nil
    }

    // MARK: - Comments

    /// The comment on the selection (or on the words under the caret).
    func showCommentPopover(over range: NSRange? = nil) {
        guard let textView, let storage = textView.textStorage else { return }
        let target = range ?? commentRange(at: textView.selectedRange().location) ?? textView.selectedRange()
        guard target.length > 0 else { NSSound.beep(); return }   // a comment needs selected words
        let existing = storage.attribute(Self.commentKey, at: target.location, effectiveRange: nil) as? String
        commentShown = target
        present(CommentPopoverView(
            comment: existing ?? "", isNew: existing == nil,
            save: { [weak self] text in self?.setComment(text, on: target) },
            remove: { [weak self] in self?.setComment("", on: target) }
        ), at: target, behavior: existing == nil ? .transient : .semitransient)
    }

    private func setComment(_ text: String, on range: NSRange) {
        closePopover()
        textView?.setSelectedRange(range)
        apply(named: String(localized: "Comment", bundle: .module)) { stored, selection in
            NoteFormatter.addComment(text, to: stored, selection: selection)
        }
    }

    /// The whole comment run at `index`, if there is one.
    func commentRange(at index: Int) -> NSRange? {
        guard let storage = textView?.textStorage, index < storage.length else { return nil }
        var range = NSRange()
        return storage.attribute(Self.commentKey, at: index, longestEffectiveRange: &range,
                                 in: NSRange(location: 0, length: storage.length)) == nil ? nil : range
    }

    /// Hovering over a commented word shows its comment.
    func hovered(at index: Int) {
        guard let range = commentRange(at: index), range != commentShown, suggestions == nil else { return }
        showCommentPopover(over: range)
    }

    static let commentKey = NSAttributedString.Key(NoteTextAttributes.CommentAttribute.name)

    // MARK: - Links

    func showLinkPopover() {
        guard let textView, let selection = Range(textView.selectedRange(), in: lastText) else { return }
        let existing = NoteLinks.link(at: selection, in: lastText)
        let target = existing.map { NSRange($0.range, in: lastText) } ?? textView.selectedRange()
        let words = existing?.label ?? String(lastText[selection].characters)
        let address = existing.map { $0.url.scheme == "northtrace" ? "" : $0.url.absoluteString } ?? ""
        present(LinkPopoverView(
            address: address, label: words, isNew: existing == nil,
            save: { [weak self] url, label in
                self?.closePopover()
                self?.textView?.setSelectedRange(target)
                self?.apply(named: String(localized: "Add Link", bundle: .module)) { stored, selection in
                    NoteLinks.insertLink(url, label: label, into: stored, replacing: selection)
                }
            },
            remove: { [weak self] in
                self?.closePopover()
                self?.textView?.setSelectedRange(target)
                self?.apply(named: String(localized: "Remove Link", bundle: .module)) { stored, selection in
                    NoteLinks.removingLink(at: selection, in: stored)
                }
            }
        ), at: target)
    }

    // MARK: - `[[` suggestions

    /// Shows, updates or closes the suggestions for the `[[query` at the caret.
    func updateSuggestions() {
        guard let textView, textView.selectedRange().length == 0 else { return closeSuggestions() }
        let caret = NoteFormatter.offsets(of: Range(textView.selectedRange(), in: lastText) ?? lastText.endIndex..<lastText.endIndex, in: lastText).lowerBound
        guard let typed = NoteLinks.typedLinkQuery(in: String(lastText.characters), caret: caret) else { return closeSuggestions() }
        let found = parent.suggestNotes(typed.query)
        guard !found.isEmpty else { return closeSuggestions() }
        let selected = suggestions.map { min($0.selected, found.count - 1) } ?? 0
        suggestions = SuggestionState(query: typed.range, notes: found, selected: selected)
        showSuggestions()
    }

    private func showSuggestions() {
        guard let suggestions, let textView = textView as? NoteEditorTextView else { return }
        let view = NoteLinkSuggestionsView(suggestions: suggestions.notes, selected: suggestions.selected) { [weak self] note in
            self?.choose(note)
        }
        if let popover, popover.isShown, commentShown == nil {
            popover.contentViewController = NSHostingController(rootView: view)
        } else {
            let caret = NSRange(location: max(textView.selectedRange().location - 1, 0), length: 1)
            present(view, at: caret)
        }
    }

    func closeSuggestions() {
        guard suggestions != nil else { return }
        suggestions = nil
        closePopover()
    }

    private func choose(_ note: NoteLinkSuggestion) {
        guard let query = suggestions?.query else { return }
        suggestions = nil
        closePopover()
        apply(named: String(localized: "Add Link", bundle: .module)) { stored, _ in
            NoteLinks.completeTypedLink(query, with: note.url, title: note.title, in: stored)
        }
    }

    /// Arrow keys, Return and Escape while the suggestions show; `true` when handled.
    func handleSuggestionCommand(_ selector: Selector) -> Bool {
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

    // MARK: - Checklist boxes

    /// A click in a checklist item's box (left of its words) ticks or unticks it.
    func clickedChecklistBox(at point: NSPoint, index: Int) -> Bool {
        guard let textView = textView as? NoteEditorTextView else { return false }
        let offset = NoteFormatter.offsets(of: Range(NSRange(location: index, length: 0), in: lastText) ?? lastText.endIndex..<lastText.endIndex, in: lastText).lowerBound
        let all = 0..<lastText.characters.count
        let lines = NoteFormatter.lineOffsets(touching: all, in: lastText)
        guard let line = lines.firstIndex(where: { $0.contains(offset) || ($0.isEmpty && $0.lowerBound == offset) }),
              NoteChecklist.items(in: lastText).contains(where: { $0.line == line })
        else { return false }
        let start = NSRange(NoteFormatter.indices(of: lines[line].lowerBound..<lines[line].lowerBound, in: lastText), in: lastText)
        guard point.x < textView.rect(for: NSRange(location: start.location, length: 1)).minX else { return false }
        apply(named: String(localized: "Check", bundle: .module)) { stored, selection in
            NoteChecklist.toggling(line: line, in: stored).map { NoteEdit(text: $0, selection: selection) }
        }
        return true
    }

    // MARK: - Right-click menu

    func addEditorItems(to menu: NSMenu, at index: Int?) {
        let perform: (NoteFormatCommand) -> Void = { [weak self] in _ = self?.perform($0) }
        func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let sub = NSMenu(title: title)
            items.forEach(sub.addItem)
            item.submenu = sub
            return item
        }
        func command(_ title: String, _ command: NoteFormatCommand) -> NSMenuItem {
            NoteMenuAction.item(title) { perform(command) }
        }
        menu.addItem(.separator())
        menu.addItem(submenu(String(localized: "Format", bundle: .module), [
            command(String(localized: "Bold", bundle: .module), .toggle(.bold)),
            command(String(localized: "Italic", bundle: .module), .toggle(.italic)),
            command(String(localized: "Underline", bundle: .module), .toggle(.underline)),
            command(String(localized: "Strikethrough", bundle: .module), .toggle(.strikethrough)),
            command(String(localized: "Code", bundle: .module), .toggle(.code)),
        ]))
        menu.addItem(submenu(String(localized: "Paragraph Style", bundle: .module), [
            command(String(localized: "Title", bundle: .module), .setBlock(.title)),
            command(String(localized: "Heading", bundle: .module), .setBlock(.heading)),
            command(String(localized: "Subheading", bundle: .module), .setBlock(.subheading)),
            command(String(localized: "Body", bundle: .module), .setBlock(.body)),
            command(String(localized: "Monospaced", bundle: .module), .setBlock(.codeBlock)),
            command(String(localized: "Quote", bundle: .module), .setBlock(.quote)),
        ]))
        menu.addItem(submenu(String(localized: "Lists", bundle: .module), [
            command(String(localized: "Bulleted List", bundle: .module), .setList(.bulleted)),
            command(String(localized: "Numbered List", bundle: .module), .setList(.numbered)),
            command(String(localized: "Checklist", bundle: .module), .setList(.checklist)),
        ]))
        menu.addItem(submenu(String(localized: "Highlight", bundle: .module),
            UserColorPalette.colors.map { color in command(color.name, .highlight(color.hex.string)) }
                + [.separator(), command(String(localized: "Remove Highlight", bundle: .module), .highlight(nil))]))
        menu.addItem(.separator())
        menu.addItem(command(String(localized: "Add Link…", bundle: .module), .insertLink))
        menu.addItem(command(String(localized: "Link to Note", bundle: .module), .insertNoteLink))
        menu.addItem(command(String(localized: "Insert Date", bundle: .module), .insertDate))
        menu.addItem(.separator())
        if let index, let range = commentRange(at: index) {
            menu.addItem(NoteMenuAction.item(String(localized: "Edit Comment…", bundle: .module)) { [weak self] in
                self?.showCommentPopover(over: range)
            })
            menu.addItem(NoteMenuAction.item(String(localized: "Remove Comment", bundle: .module)) { [weak self] in
                self?.setComment("", on: range)
            })
        } else {
            menu.addItem(command(String(localized: "Add Comment…", bundle: .module), .comment))
        }
    }
}

/// The `[[` suggestions on screen: the typed query's span, the notes, the highlighted row.
struct SuggestionState {
    let query: Range<Int>
    let notes: [NoteLinkSuggestion]
    var selected: Int
}
#endif
