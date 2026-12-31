//
//  RootView.swift
//  north_trace
//
//  Ported from Helix 1's `MainContentView` in ContentView.swift (Phase 4, file 43, split). The
//  main window: sidebar, list and detail columns, driven by one `AppRouter` per window.
//  Changes from Helix:
//  - Navigation state lives in `AppRouter` (Core, tested); this view only shows it. No
//    notification listeners: opening an item from anywhere calls the router.
//  - Each window restores its own place (scene storage), projects and folders included.
//  - The toolbar is fixed: Back and Undo are always there, only enabled or not.
//  - Helix's sheets and listeners for Quick Entry, Settings, the command palette, Spotlight,
//    archive import and the purge are gone from here; each returns with its own feature (the
//    command palette with file 87, as `CommandPaletteHost`).
//  The sidebar is `SidebarView` (files 47–53); the list and detail columns show each screen
//  as it's ported (notes: files 67–68).
//

import Core
import Design
import SwiftData
import SwiftUI

struct RootView: View {
    @State private var router = AppRouter()
    /// What the sidebar remembers, shared with the command palette (New Folder, New Project).
    @State private var sidebarState = SidebarState()
    /// This window's place, restored at launch.
    @SceneStorage("place") private var savedPlace: Data?

    var body: some View {
        NavigationSplitView {
            SidebarView()
        } content: {
            SectionColumn(section: router.section)
                .workspaceSurface(.list)
        } detail: {
            DetailColumn()
                .workspaceSurface(.detail)
        }
        // ⌘K: the command palette (file 87), which reaches the router and the sidebar's state.
        .modifier(CommandPaletteHost())
        .environment(router)
        .environment(sidebarState)
        // The menu commands (Back, Search) act on the focused window's router.
        .focusedSceneValue(router)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button {
                    router.goBack()
                } label: {
                    Label("Back", systemImage: "chevron.backward")
                }
                .disabled(!router.canGoBack)
                .help("Go back")
            }
            ToolbarItem(placement: .navigation) { UndoToolbarButton() }
        }
        .onAppear {
            router.restore(from: savedPlace)
            // A Siri or Shortcuts action, or a clicked Spotlight result, that asked to show
            // something (file 114; Spotlight in Phase 10d through the app delegate).
            IntentHandoff.shared.deliver(to: router)
        }
        .onChange(of: IntentHandoff.shared.pending) { IntentHandoff.shared.deliver(to: router) }
        .onChange(of: router.place) { savedPlace = router.saved }
    }
}

/// The list column for a section. Each section's own list replaced the placeholder as it was
/// ported (notes and folders in Phase 5, the task lists in Phase 6, projects and Today in Phase 7,
/// the Dev lists in Phase 8, Capture in Phase 10b, tags in Phase 11). The placeholder is left for
/// an item that's gone (a folder, project or tag in the Trash).
private struct SectionColumn: View {
    let section: SidebarSection

    @Environment(\.modelContext) private var context

    var body: some View {
        switch section {
        case .today:
            TodayScreen()
        case .notes:
            NoteList(folder: nil)
        case .allTasks:
            TaskList(scope: .all, title: section.displayName ?? "")
        case .upcoming:
            TaskList(scope: .upcoming, title: section.displayName ?? "")
        case .overdue:
            TaskList(scope: .overdue, title: section.displayName ?? "")
        case .flagged:
            TaskList(scope: .flagged, title: section.displayName ?? "")
        case .folder(let id):
            // A folder shows its notes; its tasks join with the task lists (Phase 6).
            if let folder = (try? context.fetch(FetchDescriptor<Folder>(predicate: #Predicate { $0.id == id })))?.first,
               !folder.isInTrash {
                NoteList(folder: folder).id(id)
            } else {
                placeholder
            }
        case .project(let id):
            // A project's page: its tasks and notes (Phase 7, file 83).
            if let project = (try? context.fetch(FetchDescriptor<Project>(predicate: #Predicate { $0.id == id })))?.first,
               !project.isInTrash {
                ProjectPage(project: project).id(id)
            } else {
                placeholder
            }
        case .tag(let id):
            // A tag's page: its tasks and notes (Phase 11, journal #501).
            if let tag = (try? context.fetch(FetchDescriptor<Core.Tag>(predicate: #Predicate { $0.id == id })))?.first,
               !tag.isInTrash {
                TagPage(tag: tag).id(id)
            } else {
                placeholder
            }
        case .capture:
            // What was captured on the iPhone or iPad, waiting to be sorted (Phase 10, file 112).
            CaptureList()
        case .search:
            SearchList()
        case .calendar:
            // Apple Calendar's events beside the tasks due (Phase 10d).
            CalendarScreen()
        case .devHome:
            DevHomeScreen()
        case .plans:
            PlanList()
        case .issues:
            IssueList()
        case .decisions:
            DecisionList()
        case .techDebt:
            TechDebtList()
        case .releases:
            ReleaseList()
        case .trash:
            TrashList()
        }
    }

    private var placeholder: some View {
        ContentUnavailableView {
            Label(section.displayName ?? String(localized: "Items"), systemImage: section.systemImage)
        } description: {
            Text("This list is being rebuilt for NorthTrace. Your items are safe in the library.")
        }
    }
}
