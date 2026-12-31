//
//  NewItemSheet.swift
//  north_trace
//
//  Ported from Helix 1's NewProjectSheet.swift and NewFolderSheet.swift (Phase 7, file 81):
//  the window that asks for a new project's or folder's name and colour. Nothing is made until
//  Create; Cancel or Escape leaves nothing behind (Joseph chose this over naming in place,
//  decision AAD008D0, 2026-11-22). Changes from Helix:
//  - One window for both (Helix had two copies of it), opened from the sidebar's New menu,
//    New Subfolder and New Folder in Project through `SidebarState.creating`.
//  - It makes the item itself through Core's `Project.makeNew` / `Folder.makeNew`, as one named
//    undo step, and opens the folder or project it went into. Helix handed the name back to
//    each caller to insert.
//  - The colour row is Design's `ColorSwatchPicker` (also the New Tag form's), and the window
//    sizes itself; Helix fixed it at 380 points with 22-point circles.
//  - The suggested name is selected with the field's own text selection, not by finding the
//    window's first responder from a `DispatchQueue` hop.
//

import Core
import Design
import SwiftData
import SwiftUI

/// What the New window is making.
enum NewSidebarItem: Identifiable {
    case project
    /// A folder inside `parent` (and its project), or in `project`, or at the top level.
    case folder(parent: Folder?, project: Project?)

    var id: String {
        switch self {
        case .project: "project"
        case .folder(let parent, let project): "folder-\(parent?.id.uuidString ?? project?.id.uuidString ?? "top")"
        }
    }
}

struct NewItemSheet: View {
    let item: NewSidebarItem

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(SidebarState.self) private var state

    @State private var name = ""
    @State private var nameSelection: TextSelection?
    @State private var color: HexColor?
    @FocusState private var nameFocused: Bool

    private var canCreate: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $name, selection: $nameSelection)
                    .focused($nameFocused)
                    .onSubmit(create)
                LabeledContent("Color") {
                    ColorSwatchPicker(selection: $color)
                }
            } header: {
                VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                    Text(title).font(.headline)
                    if let place {
                        Text("Inside \(place)")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom) {
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Create", action: create)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canCreate)
            }
            .padding(Spacing.md)
        }
        .frame(minWidth: 420)
        // As tall as its content: a grouped form would otherwise take the whole sheet.
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            name = suggestedName
            // The suggested name is selected, so typing replaces it.
            nameSelection = TextSelection(range: name.startIndex..<name.endIndex)
            nameFocused = true
        }
    }

    private var title: String {
        switch item {
        case .project: String(localized: "New Project")
        case .folder: String(localized: "New Folder")
        }
    }

    private var suggestedName: String {
        switch item {
        case .project: String(localized: "New Project")
        case .folder: String(localized: "New Folder")
        }
    }

    /// Where the new folder goes, when it isn't the top level.
    private var place: String? {
        guard case .folder(let parent, let project) = item else { return nil }
        return parent?.name ?? project?.title
    }

    private func create() {
        guard canCreate else { return }
        let hex = color?.string
        switch item {
        case .project:
            let made = UndoStep.perform(String(localized: "New Project"), undoManager: context.undoManager) {
                Project.makeNew(titled: name, colorHex: hex, context: context)
            }
            guard made != nil else { return }
        case .folder(let parent, let project):
            let made = UndoStep.perform(String(localized: "New Folder"), undoManager: context.undoManager) {
                Folder.makeNew(named: name, colorHex: hex, in: parent, project: project, context: context)
            }
            guard made != nil else { return }
            // Open what it went into, so the new folder shows.
            if let container = parent?.id ?? project?.id { state.setExpanded(container, true) }
        }
        // Saved at once, so the new item's identity is final before anything keeps it.
        try? context.save()
        dismiss()
    }
}

#Preview {
    // An in-memory store, as the tests use; previews never open the real one.
    if let container = try? CoreSchema.makeInMemoryContainer() {
        let kitchen = Folder(name: "Kitchen")
        let _ = container.mainContext.insert(kitchen)
        NewItemSheet(item: .folder(parent: kitchen, project: nil))
            .modelContainer(container)
            .environment(SidebarState())
    }
}
