//
//  NoteEditorPopovers.swift
//  Editor
//
//  Ported from Helix 1's RichTextEditorView.swift (HelixCommentPopoverView,
//  HelixWikilinkPopoverView) and NoteLinkHandling's link popover (Phase 5, file 62b): the small
//  popovers the note editor shows. Changes from Helix:
//  - Text comes from the Editor package's String Catalog (`bundle: .module`), so it's
//    translated; Helix's popovers and menus used plain strings.
//  - No fixed sizes: each popover fits its content (Helix set 270 × 172, 280 × n points).
//  - The note suggestions show where each note lives, so two notes with one title can be told
//    apart; choosing one links its id.
//  - A web address is checked (`NoteLinks.webURL`) before Add is enabled.
//

#if os(macOS)
import SwiftUI

/// Adds, edits or removes the comment on the selected words.
struct CommentPopoverView: View {
    let isNew: Bool
    let save: (String) -> Void
    let remove: () -> Void
    @State private var draft: String

    init(comment: String, isNew: Bool, save: @escaping (String) -> Void, remove: @escaping () -> Void) {
        self.isNew = isNew
        self.save = save
        self.remove = remove
        _draft = State(initialValue: comment)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label { Text("Comment", bundle: .module) } icon: { Image(systemName: "text.bubble") }
                    .font(.headline)
                Spacer()
                if !isNew {
                    Button(role: .destructive, action: remove) {
                        Label { Text("Remove Comment", bundle: .module) } icon: { Image(systemName: "trash") }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help(Text("Remove Comment", bundle: .module))
                }
            }
            TextEditor(text: $draft)
                .frame(minWidth: 240, minHeight: 72)
                .scrollContentBackground(.hidden)
                .padding(4)
                .background(.background.secondary, in: .rect(cornerRadius: 6))
            HStack {
                Spacer()
                Button { save(draft) } label: { Text("Done", bundle: .module) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(12)
    }
}

/// Adds or edits a web link on the selected words.
struct LinkPopoverView: View {
    let isNew: Bool
    let save: (URL, String) -> Void
    let remove: () -> Void
    @State private var address: String
    @State private var label: String

    init(address: String, label: String, isNew: Bool, save: @escaping (URL, String) -> Void, remove: @escaping () -> Void) {
        self.isNew = isNew
        self.save = save
        self.remove = remove
        _address = State(initialValue: address)
        _label = State(initialValue: label)
    }

    private var url: URL? { NoteLinks.webURL(from: address) }

    var body: some View {
        Form {
            TextField(text: $address, prompt: Text(verbatim: "https://")) { Text("Address", bundle: .module) }
            TextField(text: $label) { Text("Text", bundle: .module) }
        }
        .frame(minWidth: 280)
        .padding(12)
        .safeAreaInset(edge: .bottom) {
            HStack {
                if !isNew {
                    Button(role: .destructive, action: remove) { Text("Remove Link", bundle: .module) }
                }
                Spacer()
                Button { if let url { save(url, label) } } label: {
                    isNew ? Text("Add Link", bundle: .module) : Text("Done", bundle: .module)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(url == nil)
            }
            .padding([.horizontal, .bottom], 12)
        }
    }
}

/// The notes offered while someone types `[[`. Arrow keys and Return are handled by the text
/// view (it keeps the focus); a click chooses too.
struct NoteLinkSuggestionsView: View {
    let suggestions: [NoteLinkSuggestion]
    let selected: Int
    let choose: (NoteLinkSuggestion) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Link to a Note", bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
            ForEach(Array(suggestions.enumerated()), id: \.element.id) { index, suggestion in
                Button { choose(suggestion) } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(suggestion.title).lineLimit(1)
                        if !suggestion.detail.isEmpty {
                            Text(suggestion.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 8)
                    .background(index == selected ? AnyShapeStyle(.selection) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 6))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .frame(minWidth: 240, alignment: .leading)
    }
}
#endif
