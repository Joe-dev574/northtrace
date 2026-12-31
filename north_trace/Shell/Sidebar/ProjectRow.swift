//
//  ProjectRow.swift
//  north_trace
//
//  Ported from Helix 1's SidebarProjectRow.swift (Phase 4, file 49). A project in the sidebar,
//  with its folder tree when it has one, and its menu. Changes from Helix:
//  - "Delete" is Move to Trash, with the project's live tasks and notes
//    (`moveToTrashWithContents`). Helix's Delete called `context.delete`, which removed the
//    project for good, skipping the Trash.
//  - Rename, colour and archive go through the model (`rename(to:)`, `setColor(hex:)`,
//    `setArchived`), each one named undo step. Helix set the fields directly and saved; a
//    colour change didn't touch the project. New Folder in Project opens the New window
//    (`NewItemSheet`, file 81).
//  - The count is `SidebarItemCount` (live notes plus open tasks); Helix's comment said
//    "incomplete tasks" while its count added notes.
//  - New Folder in Project makes the folder and starts renaming it in place, instead of a
//    sheet (the sheets are ported with projects in Phase 7).
//  - No hover glow, scale or custom selection pill; the drop highlight is `SidebarRow`'s.
//

import Core
import SwiftData
import SwiftUI

struct ProjectRow: View {
    let project: Project
    /// The project's top-level folders, shown under it.
    let folders: [Folder]

    @Environment(SidebarState.self) private var state
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context

    var body: some View {
        if folders.isEmpty {
            row
        } else {
            DisclosureGroup(isExpanded: state.expansion(of: project.id)) {
                FolderTree(folders: folders)
            } label: {
                row
            }
        }
    }

    @ViewBuilder
    private var row: some View {
        if state.renaming == project.id {
            SidebarRenameField(name: project.title) { name in
                step(String(localized: "Rename Project")) { project.rename(to: name) }
                state.renaming = nil
            } cancel: {
                state.renaming = nil
            }
        } else {
            SidebarRow(
                section: .project(project.id),
                title: project.title,
                systemImage: SidebarSection.project(project.id).systemImage,
                color: project.colorHex,
                badge: SidebarItemCount.of(project)
            )
            .contextMenu { menu }
        }
    }

    @ViewBuilder
    private var menu: some View {
        Button("New Folder in Project…", systemImage: "folder.badge.plus") {
            state.newFolder(project: project)
        }
        Divider()
        Button("Rename") { state.renaming = project.id }
        SidebarColorMenu(current: project.colorHex) { hex in
            step(String(localized: "Change Color")) { project.setColor(hex: hex) }
        }
        Divider()
        Button("Archive") {
            leaveIfShown()
            step(String(localized: "Archive Project")) { project.setArchived(true) }
        }
        Button("Move to Trash", role: .destructive) {
            leaveIfShown()
            step(String(localized: "Move to Trash")) { project.moveToTrashWithContents() }
        }
    }

    /// A project that leaves the sidebar stops being the window's section.
    private func leaveIfShown() {
        if router.section == .project(project.id) { router.select(.start) }
    }

    @discardableResult
    private func step<Result>(_ name: String, _ change: () -> Result) -> Result {
        UndoStep.perform(name, undoManager: context.undoManager, change)
    }
}
