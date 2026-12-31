//
//  NoteFormatToolbar.swift
//  Editor
//
//  Ported from Helix 1's NoteEditorToolbar.swift (Phase 5, file 64): the note editor's
//  formatting toolbar. It sends `NoteFormatCommand`s to the open editor through its
//  `NoteEditorController` and shows what's active from `NoteFormattingState`. Changes from Helix:
//  - One fixed set of items for every note type. Helix swapped a rich-text toolbar for a
//    Markdown one by note type, and added or removed items with state ("N tasks found", End of
//    Day): toolbar items that come and go crash AppKit ("Cannot unregister separator item").
//    Here what the open editor can't do is greyed out (`controller.supports`), never removed.
//  - Highlight (palette colours) instead of a free font colour panel with a hard-coded blue
//    ring; Apple Notes' paragraph styles; real lists (no dashed list, quote is a paragraph
//    style). The menus' checkmarks and VoiceOver values come from the stored meaning.
//  - Text comes from the package's String Catalog, so it's translated.
//  - The note screen's own items (share, inspector, Writer Mode, End of Day, tasks found) live
//    in the note screen's toolbar (file 67), each always present.
//  - The items inside its menus (Add Link…, Checklist, Add Comment…) carry no shortcuts: a shortcut on a
//    button in a toolbar menu doesn't fire until the menu has been opened. The app's Format
//    menu has them instead (Add Link… ⇧⌘K, Checklist ⇧⌘7, Add Comment… ⌥⌘M; Phase 11, #502). Helix
//    bound Add Link to ⌘K, which Go to Anything also used.
//

#if os(macOS)
import Design
import SwiftUI

/// What the Attach menu asks the screen to do (the screen owns the file and photo pickers).
public enum NoteAttachChoice: Sendable {
    case picture
    case file
}

public struct NoteFormatToolbar: ToolbarContent {
    let controller: NoteEditorController
    let attach: (NoteAttachChoice) -> Void

    public init(controller: NoteEditorController, attach: @escaping (NoteAttachChoice) -> Void) {
        self.controller = controller
        self.attach = attach
    }

    private var state: NoteFormattingState { controller.formatting }

    public var body: some ToolbarContent {
        ToolbarItemGroup(placement: .automatic) {
            styleMenu
            ForEach([NoteInlineTrait.bold, .italic, .underline, .strikethrough], id: \.self) { trait in
                traitButton(trait)
            }
            highlightMenu
            listMenu
            linkMenu
            attachMenu
            insertMenu
        }
    }

    // MARK: - Items

    private var styleMenu: some View {
        Menu {
            ForEach(NoteBlockStyle.menuOrder, id: \.self) { style in
                Toggle(style.displayName, isOn: Binding(
                    get: { state.block == style && state.list == .none },
                    set: { _ in controller.perform(.setBlock(style)) }))
                .disabled(!controller.supports(.setBlock(style)))
            }
        } label: {
            Label { Text("Paragraph Style", bundle: .module) } icon: { Image(systemName: "textformat.size") }
                .foregroundStyle(state.block == .body ? AnyShapeStyle(.primary) : AnyShapeStyle(.tint))
        }
        .help(Text("Paragraph Style", bundle: .module))
        .accessibilityValue(Text(state.block.displayName))
    }

    private func traitButton(_ trait: NoteInlineTrait) -> some View {
        let isOn = state.traits.contains(trait)
        let shortcut: KeyEquivalent? = switch trait {
        case .bold: "b"
        case .italic: "i"
        case .underline: "u"
        default: nil
        }
        return Button { controller.perform(.toggle(trait)) } label: {
            Label(trait.displayName, systemImage: trait.systemImage)
        }
        .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
        .background(isOn ? AnyShapeStyle(.tint.opacity(0.18)) : AnyShapeStyle(.clear), in: .rect(cornerRadius: Radius.chip / 2))
        .keyboardShortcut(shortcut.map { KeyboardShortcut($0, modifiers: .command) })
        .help(trait.displayName)
        .accessibilityValue(isOn ? Text("On", bundle: .module) : Text("Off", bundle: .module))
        .disabled(!controller.supports(.toggle(trait)))
    }

    private var highlightMenu: some View {
        Menu {
            ForEach(UserColorPalette.colors) { color in
                Toggle(color.name, isOn: Binding(
                    get: { state.highlight == color.hex.string },
                    set: { _ in controller.perform(.highlight(color.hex.string)) }))
            }
            Divider()
            Button { controller.perform(.highlight(nil)) } label: { Text("Remove Highlight", bundle: .module) }
        } label: {
            Label { Text("Highlight", bundle: .module) } icon: { Image(systemName: "highlighter") }
                .foregroundStyle(state.highlight == nil ? AnyShapeStyle(.primary) : AnyShapeStyle(.tint))
        }
        .help(Text("Highlight", bundle: .module))
        .disabled(!controller.supports(.highlight(nil)))
    }

    private var listMenu: some View {
        Menu {
            ForEach([NoteListKind.checklist, .bulleted, .numbered], id: \.self) { kind in
                Toggle(isOn: Binding(get: { state.list == kind }, set: { _ in controller.perform(.setList(kind)) })) {
                    Label(kind.displayName, systemImage: kind.systemImage)
                }
                .disabled(!controller.supports(.setList(kind)))
            }
        } label: {
            Label { Text("Lists", bundle: .module) } icon: { Image(systemName: state.list == .none ? "list.bullet" : state.list.systemImage) }
                .foregroundStyle(state.list == .none ? AnyShapeStyle(.primary) : AnyShapeStyle(.tint))
        }
        .help(Text("Lists", bundle: .module))
        .accessibilityValue(Text(state.list.displayName))
    }

    private var linkMenu: some View {
        Menu {
            Button { controller.perform(.insertLink) } label: {
                Label { Text("Add Link…", bundle: .module) } icon: { Image(systemName: "link") }
            }
            Button { controller.perform(.insertNoteLink) } label: {
                Label { Text("Link to Note", bundle: .module) } icon: { Image(systemName: "link.badge.plus") }
            }
        } label: {
            Label { Text("Links", bundle: .module) } icon: { Image(systemName: "link") }
        }
        .help(Text("Links", bundle: .module))
        .disabled(!controller.supports(.insertLink))
    }

    private var attachMenu: some View {
        Menu {
            Button { attach(.picture) } label: {
                Label { Text("Insert Picture…", bundle: .module) } icon: { Image(systemName: "photo") }
            }
            Button { attach(.file) } label: {
                Label { Text("Attach File…", bundle: .module) } icon: { Image(systemName: "doc.badge.plus") }
            }
        } label: {
            Label { Text("Attach", bundle: .module) } icon: { Image(systemName: "paperclip") }
        }
        .help(Text("Attach", bundle: .module))
    }

    private var insertMenu: some View {
        Menu {
            Button { controller.perform(.insertDate) } label: {
                Label { Text("Insert Date", bundle: .module) } icon: { Image(systemName: "calendar") }
            }
            // Tables live in Markdown notes (decision AC022DC4); greyed out in Compose notes.
            Menu {
                ForEach([2, 3, 4], id: \.self) { columns in
                    Button { controller.perform(.insertTable(rows: 2, columns: columns)) } label: {
                        Text("\(columns) Columns", bundle: .module)
                    }
                }
            } label: {
                Label { Text("Table", bundle: .module) } icon: { Image(systemName: "tablecells") }
            }
            .disabled(!controller.supports(.insertTable(rows: 2, columns: 2)))
            Divider()
            Button { controller.perform(.comment) } label: {
                Label { Text("Add Comment…", bundle: .module) } icon: { Image(systemName: "text.bubble") }
            }
            .disabled(!controller.supports(.comment))
        } label: {
            Label { Text("Insert", bundle: .module) } icon: { Image(systemName: "plus.square.on.square") }
        }
        .help(Text("Insert", bundle: .module))
    }
}
#endif
