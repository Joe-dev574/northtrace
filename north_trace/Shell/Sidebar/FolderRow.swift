//
//  FolderRow.swift
//  north_trace
//
//  Ported from Helix 1's `FolderDropRow` in FolderTreeView.swift (Phase 4, file 50). A folder
//  in the sidebar and its menu. Helix's SidebarFolderRow.swift was used nowhere (the tree had
//  its own copy, with different drop rules), so this row replaces both. Changes from Helix:
//  - "Delete" is Move to Trash, with the folder's notes, tasks and subfolders
//    (`moveToTrashWithContents`, file 79). Helix's Delete called `context.delete`, which
//    removed the folder and every subfolder for good, skipping the Trash.
//  - Rename and colour go through the model (`rename(to:)`, `setColor(hex:)`), each one named
//    undo step. Helix's folders had no edit date (journal #34), so another device's older name
//    could win a sync conflict. New Subfolder opens the New window (`NewItemSheet`, file 81),
//    whose folder stays in this folder's project.
//  - The count leaves out the Trash (Helix counted every note, trashed ones included).
//  - The theme comes from the environment; Helix read `@AppStorage` with the legacy theme
//    names in every row.
//

import Core
import SwiftData
import SwiftUI

struct FolderRow: View {
    let folder: Folder

    @Environment(SidebarState.self) private var state
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context

    var body: some View {
        if state.renaming == folder.id {
            SidebarRenameField(name: folder.name) { name in
                step(String(localized: "Rename Folder")) { folder.rename(to: name) }
                state.renaming = nil
            } cancel: {
                state.renaming = nil
            }
        } else {
            SidebarRow(
                section: .folder(folder.id),
                title: folder.name,
                systemImage: SidebarSection.folder(folder.id).systemImage,
                color: folder.colorHex,
                badge: SidebarItemCount.of(folder)
            )
            .contextMenu { menu }
        }
    }

    @ViewBuilder
    private var menu: some View {
        Button("New Subfolder…", systemImage: "folder.badge.plus") {
            state.newFolder(in: folder)
        }
        Divider()
        Button("Rename") { state.renaming = folder.id }
        SidebarColorMenu(current: folder.colorHex) { hex in
            step(String(localized: "Change Color")) { folder.setColor(hex: hex) }
        }
        Divider()
        Button("Move to Trash", role: .destructive) {
            leaveIfShown()
            step(String(localized: "Move to Trash")) { folder.moveToTrashWithContents() }
        }
    }

    /// When the window shows this folder or one inside it, it goes back to the start.
    private func leaveIfShown() {
        guard case .folder(let shown) = router.section else { return }
        if shown == folder.id || folder.descendantIDs.contains(shown) { router.select(.start) }
    }

    @discardableResult
    private func step<Result>(_ name: String, _ change: () -> Result) -> Result {
        UndoStep.perform(name, undoManager: context.undoManager, change)
    }
}

private extension Folder {
    /// Every live folder below this one. Stops at a folder it has seen (a loop merged by sync).
    var descendantIDs: Set<UUID> {
        var seen: Set<UUID> = [id]
        var queue = sortedChildren
        while let next = queue.popLast() {
            guard seen.insert(next.id).inserted else { continue }
            queue.append(contentsOf: next.sortedChildren)
        }
        seen.remove(id)
        return seen
    }
}
