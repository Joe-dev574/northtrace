//
//  TrashList.swift
//  north_trace
//
//  Ported from Helix 1's Models/TrashView.swift (Phase 6, file 80; split, and out of Models,
//  where it never belonged): the list column for the Trash. Rows are TrashRow.swift; the rules
//  are Core's (`TrashContents`, `TrashPurge`, `TrashSchedule`). Changes from Helix:
//  - Everything that can be in the Trash is listed, in sections: projects, folders, notes, tasks,
//    captures and (since file 96) build plans, issues, decisions and releases. A project, folder
//    or plan is listed once, with what went with it; Helix listed notes or tasks only, behind a
//    segmented filter, and deleted Dev items for good.
//  - The toolbar is fixed: Empty Trash, greyed out when there's nothing. Helix's segmented
//    filter sat in the toolbar, and Empty Trash in a bar that came and went.
//  - Restore is one named undo step (⌘Z), and Restore on one note or task takes it out of a
//    folder or project still in the Trash. Delete Now and Empty Trash can't be undone, so they
//    ask first; both clear the undo history. Helix rebuilt deleted notes from a snapshot to
//    undo them, losing their tags, pictures and links, and showed its own undo toast.
//  - The footer and countdowns use the purge's 7-day rule with plural forms; Helix's footer
//    said 30 days.
//  Dropped: the iPhone branch (the phone doesn't manage the Trash), the undo toast (Undo is the
//  app's ⌘Z), and the per-kind empty states.
//

import Core
import Design
import SwiftData
import SwiftUI

struct TrashList: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue

    @Query(filter: #Predicate<Project> { $0.deletedAt != nil }) private var projects: [Project]
    @Query(filter: #Predicate<Folder> { $0.deletedAt != nil }) private var folders: [Folder]
    @Query(filter: #Predicate<Note> { $0.deletedAt != nil }) private var notes: [Note]
    @Query(filter: #Predicate<UserTask> { $0.deletedAt != nil }) private var tasks: [UserTask]
    @Query(filter: #Predicate<Capture> { $0.deletedAt != nil }) private var captures: [Capture]
    @Query(filter: #Predicate<BuildPlan> { $0.deletedAt != nil }) private var plans: [BuildPlan]
    @Query(filter: #Predicate<IssueLog> { $0.deletedAt != nil }) private var issues: [IssueLog]
    @Query(filter: #Predicate<Decision> { $0.deletedAt != nil }) private var decisions: [Decision]
    @Query(filter: #Predicate<Release> { $0.deletedAt != nil }) private var releases: [Release]
    @Query(filter: #Predicate<Constitution> { $0.deletedAt != nil }) private var constitutions: [Constitution]

    @State private var confirmsEmpty = false
    @State private var deleting: TrashEntry?

    private struct TrashSection: Identifiable {
        let title: LocalizedStringKey
        let id: String
        let entries: [TrashEntry]
    }

    /// The sections, each newest first, from Core's `TrashRows` (live items only: Empty Trash
    /// removes rows these queries still hold, and reading a removed model traps). The sidebar's
    /// badge counts the same rows.
    private var sections: [TrashSection] {
        func entries(_ records: [any SyncedRecord]) -> [TrashEntry] {
            records.sorted { ($0.deletedAt ?? .distantPast) > ($1.deletedAt ?? .distantPast) }
                .compactMap(TrashEntry.init)
        }
        return [
            TrashSection(title: "Projects", id: "projects", entries: entries(TrashRows.own(projects))),
            TrashSection(title: "Folders", id: "folders",
                         entries: entries(TrashRows.own(folders))),
            TrashSection(title: "Notes", id: "notes",
                         entries: entries(TrashRows.own(notes))),
            TrashSection(title: "Tasks", id: "tasks",
                         entries: entries(TrashRows.own(tasks))),
            TrashSection(title: "Captures", id: "captures", entries: entries(TrashRows.own(captures))),
            TrashSection(title: "Build Plans", id: "plans", entries: entries(TrashRows.own(plans))),
            TrashSection(title: "Issues", id: "issues", entries: entries(TrashRows.own(issues))),
            TrashSection(title: "Decisions", id: "decisions", entries: entries(TrashRows.own(decisions))),
            TrashSection(title: "Releases", id: "releases", entries: entries(TrashRows.own(releases))),
            TrashSection(title: "Constitutions", id: "constitutions", entries: entries(TrashRows.own(constitutions))),
        ].filter { !$0.entries.isEmpty }
    }

    /// Everything that Empty Trash removes.
    private var itemCount: Int {
        [projects.count, folders.count, notes.count, tasks.count, captures.count,
         plans.count, issues.count, decisions.count, releases.count, constitutions.count].reduce(0, +)
    }

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        let sections = sections
        list(sections, theme: theme)
        .modifier(TrashConfirmations(confirmsEmpty: $confirmsEmpty, deleting: $deleting, itemCount: itemCount,
                                     emptyTrash: emptyTrash, deleteNow: deleteNow))
        .scrollContentBackground(.hidden)
        .overlay {
            if sections.isEmpty {
                ContentUnavailableView {
                    Label("The Trash Is Empty", systemImage: "trash")
                } description: {
                    Text("Things you delete wait here for \(TrashSchedule.retentionDays) days, so you can put them back.")
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !sections.isEmpty {
                Text("Items are deleted for good \(TrashSchedule.retentionDays) days after they're moved to the Trash.")
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Spacing.md)
                    .padding(.vertical, Spacing.sm)
                    .workspaceSurface(.chrome)
            }
        }
        .navigationTitle(SidebarSection.trash.displayName ?? "")
        .toolbar {
            // The same item whatever the Trash holds: toolbars are fixed per screen.
            ToolbarItem(placement: .primaryAction) {
                Button("Empty Trash", systemImage: "trash.slash", role: .destructive) { confirmsEmpty = true }
                    .disabled(itemCount == 0)
                    .help("Delete everything in the Trash for good")
            }
        }
    }

    private func list(_ sections: [TrashSection], theme: WorkspaceTheme) -> some View {
        List(selection: Binding(get: { router.detail }, set: { router.show($0) })) {
            ForEach(sections) { section in
                Section(section.title) {
                    ForEach(section.entries) { entry in
                        TrashRow(entry: entry, theme: theme)
                            .contextMenu { menu(for: entry) }
                            .tag(entry.target)
                            .themedSelection(entry.target, router: router)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func menu(for entry: TrashEntry) -> some View {
        Button("Restore") {
            UndoStep.perform(String(localized: "Restore"), undoManager: context.undoManager) {
                TrashRestore.restore(entry.record)
            }
        }
        Divider()
        Button("Delete Now…", role: .destructive) { deleting = entry }
    }

    private func deleteNow(_ entry: TrashEntry) {
        if router.detail == entry.target { router.show(nil) }
        TrashPurge.deleteNow(entry.record, in: context)
    }

    private func emptyTrash() {
        // The detail column lets go of a trashed item before it's removed.
        if let shown = router.detail, shown.record(in: context)?.isInTrash == true { router.show(nil) }
        TrashPurge.emptyTrash(in: context)
    }
}

/// The questions asked before what can't be undone: Empty Trash and Delete Now.
private struct TrashConfirmations: ViewModifier {
    @Binding var confirmsEmpty: Bool
    @Binding var deleting: TrashEntry?
    let itemCount: Int
    let emptyTrash: () -> Void
    let deleteNow: (TrashEntry) -> Void

    func body(content: Content) -> some View {
        content
            .alert("Empty the Trash?", isPresented: $confirmsEmpty) {
                Button("Empty Trash", role: .destructive, action: emptyTrash)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("\(itemCount) items will be deleted for good. This can't be undone.")
            }
            .alert("Delete for good?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                   presenting: deleting) { entry in
                Button("Delete Now", role: .destructive) { deleteNow(entry) }
                Button("Cancel", role: .cancel) {}
            } message: { entry in
                if entry.contentsCount > 0 {
                    Text("“\(entry.displayTitle)” and the \(entry.contentsCount) items that went with it will be deleted for good. This can't be undone.")
                } else {
                    Text("“\(entry.displayTitle)” will be deleted for good. This can't be undone.")
                }
            }
    }
}
