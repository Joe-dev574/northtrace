//
//  NoteEditorTextView.swift
//  Editor
//
//  Ported from HelixTextView in Helix 1's RichTextEditorView.swift (Phase 5, file 62b): the
//  note editor's NSTextView. It only turns mouse and key events into questions for its
//  coordinator (NoteTextView+Popovers), which owns the text and the popovers. Changes from
//  Helix:
//  - TextKit 2 throughout: positions come from `characterIndexForInsertion(at:)` and
//    `firstRect(forCharacterRange:actualRange:)`, never `layoutManager`, which would switch the
//    view to TextKit 1 for good (Helix's hover, margin marks and menu all used it).
//  - Paste and drop are the system's: a picture arrives as an attachment and the coordinator
//    stores it on the note. Helix overrode paste and rewrote the system clipboard.
//  - Clicking a checklist item's box ticks it.
//  - Arrow keys and Return drive the `[[` suggestions while they're showing, by key meaning
//    (moveUp:, insertNewline:) rather than Helix's raw key codes.
//  - The comment's margin mark is gone: a comment is already shown by its dotted underline.
//

#if os(macOS)
import AppKit

final class NoteEditorTextView: NSTextView {
    weak var host: NoteTextView.Coordinator?
    private var hoverArea: NSTrackingArea?

    // MARK: - Positions (TextKit 2 safe)

    /// The character under `point` (view coordinates), or `nil` past the end.
    func characterIndex(at point: NSPoint) -> Int? {
        let index = characterIndexForInsertion(at: point)
        guard let length = textStorage?.length, length > 0 else { return nil }
        return min(index, length - 1)
    }

    /// Where `range` is drawn, in view coordinates (its first line).
    func rect(for range: NSRange) -> NSRect {
        let onScreen = firstRect(forCharacterRange: range, actualRange: nil)
        guard let window else { return .zero }
        return convert(window.convertFromScreen(onScreen), from: nil)
    }

    // MARK: - Mouse

    override func updateTrackingAreas() {
        if let hoverArea { removeTrackingArea(hoverArea) }
        super.updateTrackingAreas()
        let area = NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        let point = convert(event.locationInWindow, from: nil)
        if let index = characterIndex(at: point) { host?.hovered(at: index) }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let index = characterIndex(at: point), host?.clickedChecklistBox(at: point, index: index) == true { return }
        super.mouseDown(with: event)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()
        let point = convert(event.locationInWindow, from: nil)
        host?.addEditorItems(to: menu, at: characterIndex(at: point))
        return menu
    }

    // MARK: - Keys for the suggestions list

    override func doCommand(by selector: Selector) {
        if host?.handleSuggestionCommand(selector) == true { return }
        super.doCommand(by: selector)
    }
}

/// A menu item that runs a closure (the item keeps it alive).
final class NoteMenuAction: NSObject {
    private let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
    @objc func runAction() { run() }

    static func item(_ title: String, symbol: String? = nil, _ run: @escaping () -> Void) -> NSMenuItem {
        let action = NoteMenuAction(run)
        let item = NSMenuItem(title: title, action: #selector(runAction), keyEquivalent: "")
        item.target = action
        item.representedObject = action
        if let symbol { item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        return item
    }
}
#endif
