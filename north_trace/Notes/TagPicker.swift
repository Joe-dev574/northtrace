//
//  TagPicker.swift
//  north_trace
//
//  Ported from Helix 1's TagPickerView.swift (Phase 5, file 65): the Tags menu on a note or
//  task, with New Tag…, and the chips that show an item's tags. Changes from Helix:
//  - It takes the note or task itself (`Taggable`), not a binding to its tag list, and tags
//    through `toggleTag` / `Tag.named`, so both sides are set, the item is touched and each
//    change is one named undo step. Helix edited the array directly: one side, no edit date,
//    no undo.
//  - Tags in the Trash aren't offered (Helix's menu listed them), and the chips leave them out.
//  - Menu items are toggles, so the checkmark and VoiceOver's "selected" come from the menu.
//  - The colour swatches are symbols that scale with the text size and are labelled with the
//    colour's name, instead of fixed 24-point circles with a white tick; no fixed popover width.
//  - The chips wrap onto more lines (`FlowStack`) instead of running off the inspector's edge.
//  The phone shows tags but doesn't edit them; when its reading screens arrive (Phase 10c),
//  `TagChips` moves to a package both apps use.
//

import Core
import Design
import SwiftData
import SwiftUI

struct TagPicker: View {
    let item: any Taggable

    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Core.Tag> { $0.deletedAt == nil }, sort: \Core.Tag.name)
    private var tags: [Core.Tag]

    @State private var isCreating = false

    var body: some View {
        Menu {
            if tags.isEmpty {
                Text("No tags yet")
            } else {
                ForEach(tags) { tag in
                    Toggle(tag.name, isOn: Binding(
                        get: { item.hasTag(tag) },
                        set: { isOn in
                            step(isOn ? String(localized: "Add Tag") : String(localized: "Remove Tag")) {
                                item.toggleTag(tag)
                            }
                        }))
                }
            }
            Divider()
            Button("New Tag…") { isCreating = true }
        } label: {
            Label("Tags", systemImage: "tag")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .popover(isPresented: $isCreating) {
            NewTagForm { name, color in
                step(String(localized: "Add Tag")) {
                    if let tag = Core.Tag.named(name, colorHex: color.string, in: context), !item.hasTag(tag) {
                        item.addTag(tag)
                    }
                }
                isCreating = false
            } cancel: {
                isCreating = false
            }
        }
    }

    private func step(_ name: String, _ change: () -> Void) {
        UndoStep.perform(name, undoManager: context.undoManager, change)
    }
}

/// The New Tag popover: a name and a colour from the palette.
private struct NewTagForm: View {
    let create: (String, HexColor) -> Void
    let cancel: () -> Void

    @State private var name = ""
    @State private var color: HexColor? = UserColorPalette.defaultColor

    private var canCreate: Bool { !Core.Tag.normalizedName(name).isEmpty }
    private var chosenColor: HexColor { color ?? UserColorPalette.defaultColor }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("New Tag").font(.headline)
            TextField("Tag name", text: $name)
                .textFieldStyle(.roundedBorder)
                .onSubmit { if canCreate { create(name, chosenColor) } }
            // A tag always has a colour, so there's no Default choice.
            ColorSwatchPicker(selection: $color, allowsDefault: false)
            HStack {
                Button("Cancel", role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Create") { create(name, chosenColor) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canCreate)
            }
        }
        .padding(Spacing.md)
    }
}

/// An item's tags as small coloured chips, wrapping onto more lines when there are many.
struct TagChips: View {
    let tags: [Core.Tag]

    var body: some View {
        FlowStack(spacing: Spacing.xs) {
            ForEach(tags) { tag in
                let tint = Color(hex: tag.colorHex ?? UserColorPalette.defaultColor.string)
                Label {
                    Text(tag.name)
                } icon: {
                    Image(systemName: "circle.fill")
                        .imageScale(.small)
                        .foregroundStyle(tint)
                }
                .labelStyle(.titleAndIcon)
                .font(.caption)
                .padding(.horizontal, Spacing.sm)
                .padding(.vertical, Spacing.xs / 2)
                .background(tint.opacity(0.12), in: Capsule())
            }
        }
        .accessibilityElement(children: .combine)
    }
}
