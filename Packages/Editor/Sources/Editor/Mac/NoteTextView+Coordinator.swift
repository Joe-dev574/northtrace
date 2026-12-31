//
//  NoteTextView+Coordinator.swift
//  Editor
//
//  Ported from the Coordinator in Helix 1's RichTextEditorView.swift (Phase 5, file 62, split).
//  Keeps the text view and the stored body in step, and carries out the toolbar's commands.
//  Changes from Helix:
//  - After every edit the text is read back to its meaning (NoteTextConverter) and restyled;
//    commands, Return and the toolbar's state use the pure, tested rules (NoteFormatter,
//    NoteFormattingState) on that stored text. Helix read bold from fonts and paragraph styles
//    from exact point sizes (36 = Title, 28 = Title 2…), and lists from typed prefixes.
//  - A command is one named undo step in the editor's own undo history (the undo router puts
//    the focused editor's history first). Loading another note starts a fresh history.
//  - Clicking a NorthTrace link opens it through `openLink` (the app's router, by id); Helix
//    posted a notification with the note's title in `userInfo`.
//  - Very large notes (over 50,000 characters) are read back after a short pause in typing,
//    and always before the editor closes, loses focus, or the app goes inactive or quits.
//  - An empty note starts in the Title style, as in Notes (Helix: a fixed 28 pt bold font).
//  - Dropped: the per-keystroke `[[title]]` link decoration (links are real links by id now).
//

#if os(macOS)
import AppKit

extension NoteTextView {

    @MainActor
    public final class Coordinator: NSObject, NSTextViewDelegate, NSTextStorageDelegate, NoteEditing {
        var parent: NoteTextView
        private(set) var loadedNoteID: UUID?
        private(set) var lastText = AttributedString()
        weak var textView: NSTextView?
        /// The popover on screen (a comment, a link, or the `[[` suggestions).
        var popover: NSPopover?
        /// The comment run whose popover is showing (so hovering it again doesn't reopen it).
        var commentShown: NSRange?
        /// The `[[` suggestions while they're showing.
        var suggestions: SuggestionState?

        /// This editor's own undo history (the undo router reads the focused text view's).
        let undoHistory = UndoManager()
        /// Character styles toggled with nothing selected, for the next typed text.
        private var typingTraits: Set<NoteInlineTrait>?

        /// Above this many characters, reading the text back waits for a pause in typing.
        static let batchedReadBackThreshold = 50_000
        private var pendingReadBack: Task<Void, Never>?
        private var observers: [NSObjectProtocol] = []
        /// Set while the coordinator itself writes the text view's contents, so the storage's
        /// edits aren't taken for the person's.
        private var isUpdating = false
        /// The characters changed outside typing (Undo, Redo) and haven't been read back yet.
        private var needsReadBack = false

        init(parent: NoteTextView) {
            self.parent = parent
            super.init()
            // Never lose a batched edit: write it when the app goes inactive or quits.
            for name in [NSApplication.willResignActiveNotification, NSApplication.willTerminateNotification] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.flushPendingReadBack() }
                })
            }
        }

        isolated deinit {
            observers.forEach(NotificationCenter.default.removeObserver)
        }

        func attach(to textView: NSTextView) {
            self.textView = textView
            (textView as? NoteEditorTextView)?.host = self
            parent.controller?.attach(self)
        }

        func load(_ text: AttributedString, noteID: UUID, into textView: NSTextView) {
            pendingReadBack?.cancel()
            pendingReadBack = nil
            isUpdating = true
            textView.textStorage?.setAttributedString(NoteTextConverter.display(text, pictures: parent.pictures))
            isUpdating = false
            needsReadBack = false
            // Undo belongs to one note: never undo into the previous note's text.
            if noteID != loadedNoteID { undoHistory.removeAllActions() }
            loadedNoteID = noteID
            lastText = text
            typingTraits = nil
            if text.characters.isEmpty {
                textView.typingAttributes = NoteTextConverter.typingAttributes(
                    traits: [], paragraph: NoteParagraph(intent: PresentationIntent(.header(level: 1), identity: 1), checklist: nil))
            }
            publishState()
        }

        // MARK: - Editing

        public func undoManager(for view: NSTextView) -> UndoManager? { undoHistory }

        public func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            textChanged(in: textView)
        }

        /// Every change to the characters, however it was made. NSTextView doesn't call
        /// `textDidChange` for Undo and Redo, so without this the stored body kept the text that
        /// was undone (found porting the Markdown editor, file 71). The read-back waits until
        /// the edit is over: the storage can't be restyled in the middle of one.
        public func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
                                range editedRange: NSRange, changeInLength delta: Int) {
            guard editedMask.contains(.editedCharacters), !isUpdating else { return }
            needsReadBack = true
            Task { [weak self] in
                guard let self, self.needsReadBack, let textView = self.textView else { return }
                self.textChanged(in: textView)
            }
        }

        /// The text view's characters changed: read them back now, or after a pause in typing
        /// for a very large note.
        private func textChanged(in textView: NSTextView) {
            // Leave text being composed (an input method's marked text) alone until it's committed.
            guard !textView.hasMarkedText() else { return }
            if (textView.textStorage?.length ?? 0) > Self.batchedReadBackThreshold {
                pendingReadBack?.cancel()
                pendingReadBack = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(300))
                    guard !Task.isCancelled else { return }
                    self?.flushPendingReadBack(force: true)
                }
            } else {
                readBack()
            }
        }

        public func textDidEndEditing(_ notification: Notification) {
            flushPendingReadBack()
        }

        /// Writes a batched edit now (nothing when none is waiting).
        func flushPendingReadBack(force: Bool = false) {
            guard force || pendingReadBack != nil else { return }
            pendingReadBack?.cancel()
            pendingReadBack = nil
            readBack()
        }

        /// Reads the text view's contents back to the stored body and restyles it.
        private func readBack() {
            guard let textView, let storage = textView.textStorage else { return }
            needsReadBack = false
            isUpdating = true
            defer { isUpdating = false }
            storage.beginEditing()
            NoteTextConverter.adoptNewPictures(in: storage, pictures: parent.pictures)
            // Items typed into a list arrive unnumbered; the stored numbers follow the list.
            let stored = NoteFormatter.renumberingLists(in: NoteTextConverter.storedText(from: storage))
            restyle(storage, as: stored)
            storage.endEditing()
            lastText = stored
            parent.text = stored
            publishState()
            updateSuggestions()
        }

        /// Gives the text view's contents the display attributes of `stored`, keeping the
        /// picture attachments already on screen (so pictures don't reload on every key).
        private func restyle(_ storage: NSTextStorage, as stored: AttributedString) {
            let fresh = NoteTextConverter.display(stored, pictures: .none)
            guard fresh.length == storage.length else {
                storage.setAttributedString(NoteTextConverter.display(stored, pictures: parent.pictures))
                return
            }
            fresh.enumerateAttributes(in: NSRange(location: 0, length: fresh.length)) { attributes, range, _ in
                var attributes = attributes
                if attributes[.attachment] != nil,
                   let shown = storage.attribute(.attachment, at: range.location, effectiveRange: nil) {
                    attributes[.attachment] = shown
                }
                storage.setAttributes(attributes, range: range)
            }
        }

        // MARK: - Selection and the toolbar's state

        public func textViewDidChangeSelection(_ notification: Notification) {
            // A caret toggle (bold with nothing selected) lasts until the caret moves.
            typingTraits = nil
            publishState()
            updateSuggestions()
        }

        func selection() -> Range<AttributedString.Index>? {
            guard let textView else { return nil }
            return Range(textView.selectedRange(), in: lastText)
        }

        private func publishState() {
            guard let controller = parent.controller, let selection = selection() else { return }
            var state = NoteFormattingState(of: lastText, selection: selection)
            if let typingTraits { state.traits = typingTraits }
            if controller.formatting != state { controller.formatting = state }
        }

        // MARK: - Return and links

        public func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            guard commandSelector == #selector(NSResponder.insertNewline(_:)) else { return false }
            flushPendingReadBack()
            guard let selection = selection(), let edit = NoteFormatter.returnKey(in: lastText, selection: selection) else { return false }
            show(edit, named: nil)
            return true
        }

        public func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            let url = (link as? URL) ?? (link as? String).flatMap(URL.init(string:))
            guard let url, url.scheme == "northtrace" else { return false }   // web links: the browser
            return parent.openLink(url)
        }

        // MARK: - Commands (NoteEditing)

        func perform(_ command: NoteFormatCommand) -> Bool {
            flushPendingReadBack()
            if let prompted = presentPrompt(for: command) { return prompted }
            guard let selection = selection(), let edit = NoteFormatter.apply(command, to: lastText, selection: selection) else {
                return false
            }
            show(edit, named: Self.actionName(for: command))
            return true
        }

        /// The rich-text editor does every formatting command.
        /// Everything but tables: Compose notes have none in the first release (AC022DC4).
        func supports(_ command: NoteFormatCommand) -> Bool {
            if case .insertTable = command { return false }
            return true
        }

        func apply(named action: String, _ make: (AttributedString, Range<AttributedString.Index>) -> NoteEdit?) {
            flushPendingReadBack()
            guard let selection = selection(), let edit = make(lastText, selection) else { return }
            show(edit, named: action)
        }

        /// Puts an edit on screen as one undo step, then its selection and typing style.
        private func show(_ edit: NoteEdit, named action: String?) {
            guard let textView else { return }
            if edit.text != lastText {
                replace(with: edit.text, selection: NSRange(edit.selection, in: edit.text), action: action)
            } else {
                textView.setSelectedRange(NSRange(edit.selection, in: edit.text))
            }
            if let paragraph = edit.typingParagraph {
                textView.typingAttributes = NoteTextConverter.typingAttributes(traits: [], paragraph: paragraph)
            }
            if let traits = edit.typingTraits {
                let paragraph = NoteParagraph(intent: Self.paragraphIntent(in: lastText, at: edit.selection), checklist: nil)
                textView.typingAttributes = NoteTextConverter.typingAttributes(traits: traits, paragraph: paragraph)
                typingTraits = traits
            }
            publishState()
        }

        /// Replaces the whole text as one undo step, registered here so undo and redo come back
        /// through the same read-back as typing. (NSTextView's own undo of a whole-text replace
        /// doesn't tell its delegate, so the stored body would miss it.)
        private func replace(with text: AttributedString, selection: NSRange, action: String?) {
            guard let textView, let storage = textView.textStorage else { return }
            let previous = lastText
            let previousSelection = textView.selectedRange()
            textView.breakUndoCoalescing()
            storage.setAttributedString(NoteTextConverter.display(text, pictures: parent.pictures))
            readBack()
            textView.setSelectedRange(selection)
            undoHistory.registerUndo(withTarget: self) { coordinator in
                MainActor.assumeIsolated {
                    coordinator.replace(with: previous, selection: previousSelection, action: action)
                }
            }
            if let action { undoHistory.setActionName(action) }
        }

        private static func paragraphIntent(in text: AttributedString, at selection: Range<AttributedString.Index>) -> PresentationIntent? {
            guard !text.characters.isEmpty else { return nil }
            let index = selection.lowerBound == text.endIndex ? text.characters.index(before: text.endIndex) : selection.lowerBound
            return text[index..<text.characters.index(after: index)].presentationIntent
        }

        /// The Edit menu's name for a command's undo step ("Undo Bold").
        static func actionName(for command: NoteFormatCommand) -> String? {
            switch command {
            case .toggle(.bold): String(localized: "Bold", bundle: .module)
            case .toggle(.italic): String(localized: "Italic", bundle: .module)
            case .toggle(.underline): String(localized: "Underline", bundle: .module)
            case .toggle(.strikethrough): String(localized: "Strikethrough", bundle: .module)
            case .toggle(.code): String(localized: "Code", bundle: .module)
            case .setBlock: String(localized: "Paragraph Style", bundle: .module)
            case .setList: String(localized: "List", bundle: .module)
            case .highlight: String(localized: "Highlight", bundle: .module)
            case .insertDate: String(localized: "Insert Date", bundle: .module)
            case .insertTable: String(localized: "Insert Table", bundle: .module)
            case .insertLink, .insertNoteLink, .comment: nil
            }
        }
    }
}
#endif
