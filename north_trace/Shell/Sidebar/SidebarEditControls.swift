//
//  SidebarEditControls.swift
//  north_trace
//
//  Phase 4 (files 49–51): the in-place rename field and the colour menu shared by folder and
//  project rows. Helix wrote both three times (project row, folder row, the tree's folder row).
//  Changes from Helix:
//  - Colours come from `UserColorPalette` and are stored through the model's `setColor(hex:)`,
//    which validates them. Helix's full colour picker read `cgColor.components` and crashed on
//    grey colours (journal #9); a picker returns with the project inspector (Phase 7).
//  - A rename that's blank is refused by the model, and leaving the field saves the name, as
//    in Finder (Helix's field stayed open until Return or Escape).
//

import Core
import Design
import SwiftUI

/// Edits a name in place: Return or clicking away saves, Escape cancels.
struct SidebarRenameField: View {
    let name: String
    let commit: (String) -> Void
    let cancel: () -> Void

    @State private var text = ""
    @State private var finished = false
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Name", text: $text)
            .textFieldStyle(.roundedBorder)
            .focused($focused)
            .onSubmit { finish(save: true) }
            .onExitCommand { finish(save: false) }
            .onChange(of: focused) { if !focused { finish(save: true) } }
            .onAppear {
                text = name
                focused = true
            }
    }

    private func finish(save: Bool) {
        guard !finished else { return }
        finished = true
        save ? commit(text) : cancel()
    }
}

/// Picks a palette colour, or the default, for a folder or project.
struct SidebarColorMenu: View {
    let current: String?
    let choose: (String?) -> Void

    var body: some View {
        Picker("Color", selection: Binding(get: { current }, set: { choose($0) })) {
            Text("Default").tag(String?.none)
            Divider()
            ForEach(UserColorPalette.colors) { color in
                Text(color.name).tag(String?.some(color.hex.string))
            }
        }
        .pickerStyle(.menu)
    }
}
