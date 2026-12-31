//
//  SidebarView.swift
//  north_trace
//
//  Ported from Helix 1's SidebarView.swift (Phase 4, file 53, split: each section is its own
//  view). The window's sidebar: Library, Tasks, the person's folders, projects and tags, the
//  Dev module, and the Trash. Selecting a row asks the window's `AppRouter`. Changes from
//  Helix:
//  - Selection is the router's section, so Back, window restore and opening an item from
//    anywhere all show in the sidebar. Helix bound the List to a `SidebarItem` holding live
//    models.
//  - Sections are their own views, each with its own queries and counts (Helix's file was
//    619 lines, with every query and count in one view).
//  - New Folder and New Project are always there, in one toolbar menu at the top of the
//    sidebar (two buttons didn't fit once the note screens filled the toolbar, file 69). New Folder is ⇧⌘N, as in Apple
//    Notes; Helix used ⇧⌘F. Each opens the New window (`NewItemSheet`, file 81).
//  - No hand-drawn gradient behind the sidebar (Helix faded the tint into black, with
//    fixed opacities, over every theme); the sidebar keeps the system's material and rows
//    take the theme's tint.
//

import Core
import SwiftData
import SwiftUI

struct SidebarView: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    /// The window's (RootView's), so the command palette can open New Folder and New Project too.
    @Environment(SidebarState.self) private var state

    var body: some View {
        List(selection: selection) {
            LibrarySections()
            FoldersSection()
            DevSection()
            ProjectsSection()
            TagsSection()
            TrashSection()
        }
        .navigationSplitViewColumnWidth(min: 200, ideal: 240)
        // One toolbar button with a menu: the sidebar's part of the toolbar has room for one
        // item beside the sidebar button. As two buttons, AppKit moved New Project into the
        // window's overflow menu once the note list and note screen added theirs (files 64–69);
        // `visibilityPriority`, which could have kept both, needs macOS 26.1.
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Menu {
                    // Their shortcuts are on File ▸ New (`NewItemCommands`): a shortcut on a
                    // button inside a toolbar menu doesn't fire until the menu is opened.
                    Button("New Folder…", systemImage: "folder.badge.plus") { state.newFolder() }
                    Button("New Project…", systemImage: "folder.badge.gearshape") { state.newProject() }
                } label: {
                    Label("New Folder or Project", systemImage: "folder.badge.plus")
                }
                .help("New Folder (⇧⌘N) or New Project (⌃⌘P)")
            }
        }
        .sheet(item: Bindable(state).creating) { item in
            NewItemSheet(item: item).environment(state)
        }
    }

    /// The list's selection is the router's section.
    private var selection: Binding<SidebarSection?> {
        Binding(get: { router.section }, set: { if let section = $0 { router.select(section) } })
    }
}
