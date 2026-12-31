//
//  FolderTree.swift
//  north_trace
//
//  Ported from Helix 1's FolderTreeView.swift (Phase 4, file 51). A folder tree: each folder
//  with subfolders opens and closes, and remembers whether it was open. Changes from Helix:
//  - A recursive view type instead of a recursive function returning `AnyView` (Helix's
//    comment said opaque types couldn't recurse; a view struct can).
//  - Children are `sortedChildren`: live folders only, by name. Helix's header still described
//    `OutlineGroup` and `childrenOrNil`, which it no longer used.
//  - Open folders live in `SidebarState`, shared with project rows.
//  - The row and its menu are `FolderRow`.
//  The tree starts from folders with no parent, and each folder has one parent, so a loop
//  merged by sync can't hang below a root: its folders simply don't show until it's repaired.
//

import Core
import SwiftUI

struct FolderTree: View {
    /// The top-level folders to show, already sorted.
    let folders: [Folder]

    var body: some View {
        ForEach(folders) { folder in
            FolderNode(folder: folder)
        }
    }
}

private struct FolderNode: View {
    let folder: Folder

    @Environment(SidebarState.self) private var state

    var body: some View {
        let children = folder.isLive ? folder.sortedChildren : []
        if children.isEmpty {
            FolderRow(folder: folder)
        } else {
            DisclosureGroup(isExpanded: state.expansion(of: folder.id)) {
                ForEach(children) { child in
                    FolderNode(folder: child)
                }
            } label: {
                FolderRow(folder: folder)
            }
        }
    }
}
