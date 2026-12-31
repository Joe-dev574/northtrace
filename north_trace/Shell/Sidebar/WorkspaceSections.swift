//
//  WorkspaceSections.swift
//  north_trace
//
//  Split from Helix 1's SidebarView.swift (Phase 4, file 53): the person's own folders,
//  projects and tags. Changes from Helix:
//  - Trashed and archived items stay out (the queries skip `deletedAt`), and rows check
//    `isLive` so a purge can't crash a redraw.
//  - Reordering projects goes through `Project.applyOrder`, one undo step that touches only
//    the projects that moved. Helix renumbered every project without touching any.
//  - Tags have their own section, and a tag row takes notes and tasks dropped on it. Helix's
//    header promised a Tags section that the sidebar never drew.
//  - Capture and Trash moved out of this section (Library at the top, Trash at the bottom).
//

import Core
import SwiftData
import SwiftUI

/// Live top-level folders, split into loose ones and each project's.
private struct RootFolders {
    let loose: [Folder]
    let byProject: [UUID: [Folder]]

    init(_ folders: [Folder]) {
        let sorted = folders
            .filter(\.isLive)
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        loose = sorted.filter { $0.project == nil }
        byProject = Dictionary(grouping: sorted.compactMap { folder in folder.project.map { ($0.id, folder) } }, by: \.0)
            .mapValues { $0.map(\.1) }
    }
}

struct FoldersSection: View {
    @Query(filter: #Predicate<Folder> { $0.deletedAt == nil && $0.parent == nil && !$0.isArchived })
    private var roots: [Folder]

    var body: some View {
        let loose = RootFolders(roots).loose
        if !loose.isEmpty {
            Section("Folders") {
                FolderTree(folders: loose)
            }
        }
    }
}

struct ProjectsSection: View {
    @Query(ProjectsSection.listed) private var projects: [Project]
    @Query(filter: #Predicate<Folder> { $0.deletedAt == nil && $0.parent == nil && !$0.isArchived })
    private var roots: [Folder]

    /// Live, unarchived projects in the person's order (split out: inline, it was too slow to
    /// type-check).
    private static var listed: FetchDescriptor<Project> {
        FetchDescriptor(
            predicate: #Predicate { $0.deletedAt == nil && !$0.isArchived },
            sortBy: [SortDescriptor(\.sortOrder), SortDescriptor(\.createdAt)]
        )
    }

    @AppStorage("sidebar.projectsExpanded") private var isExpanded = true
    @Environment(SidebarState.self) private var state
    @Environment(\.modelContext) private var context

    var body: some View {
        let live = projects.filter(\.isLive)
        let folders = RootFolders(roots).byProject
        Section("Projects", isExpanded: $isExpanded) {
            ForEach(live) { project in
                ProjectRow(project: project, folders: folders[project.id] ?? [])
            }
            .onMove { from, to in
                var order = live
                order.move(fromOffsets: from, toOffset: to)
                UndoStep.perform(String(localized: "Reorder Projects"), undoManager: context.undoManager) {
                    Project.applyOrder(order)
                }
            }
            if live.isEmpty {
                Button("New Project…", systemImage: "folder.badge.plus") { state.newProject() }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Make a project to group tasks, notes and folders (⌃⌘P)")
            }
        }
    }
}

struct TagsSection: View {
    @Query(filter: #Predicate<Core.Tag> { $0.deletedAt == nil }, sort: \Core.Tag.name)
    private var tags: [Core.Tag]
    @AppStorage("sidebar.tagsExpanded") private var isExpanded = true
    
    var body: some View {
        let live = tags.filter(\.isLive)
        if !live.isEmpty {
            Section("Tags", isExpanded: $isExpanded) {
                ForEach(live) { tag in
                    SidebarRow(
                        section: .tag(tag.id),
                        title: tag.name,
                        systemImage: SidebarSection.tag(tag.id).systemImage,
                        color: tag.colorHex,
                        badge: SidebarItemCount.of(tag)
                    )
                }
            }
        }
    }
}
