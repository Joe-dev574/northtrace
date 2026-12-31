//
//  TaskList.swift
//  north_trace
//
//  Ported from Helix 1's TaskListView.swift (Phase 6, file 76): the list column for All Tasks,
//  Upcoming, Overdue and Flagged (and, later, a project's, folder's or tag's tasks). Which
//  tasks each list holds, the sort orders, the filter and reordering are `TaskListing` (Core,
//  tested); rows are TaskRow.swift; New Task is NewTaskSheet.swift. Changes from Helix:
//  - Selection is the router's (`router.show`); Helix bound a `ContentItem`.
//  - The toolbar is fixed: New Task and Sort in every list. In Overdue, New Task is greyed out
//    (a new task can't be overdue); Helix took the button away there, which is also how
//    toolbar items that come and go crash AppKit.
//  - The sort order has stable names and is remembered; dragging is offered only in Manual
//    order with no filter (Helix showed a "Custom Sort Required" alert after the drag).
//  - Every change is one named undo step; reordering touches only the tasks that moved.
//  - The Completed group is a collapsible section with a plural count ("1 completed").
//  Dropped: the focus banner and filter (focus filters are dropped), the Capture list (Capture
//  is its own model, reviewed in its own screen in Phase 10b), the Trash list (file 80), the
//  project page's shared controls (Phase 7), the swipe-to-delete that deleted for good from
//  the Trash, and the haptic on reorder.
//  - A project's list starts with its header (`ProjectHeader`, file 82), and inside the project
//    page (file 83) the list reads the page's search and adds no toolbar of its own
//    (`ProjectListControls`, `StandaloneListChrome`). ⌘T stays the system's Show Fonts; New Task is
//  File ▸ New Task… (⇧⌘T, `NewItemCommands`, Phase 11).
//

import Core
import Design
import SwiftData
import SwiftUI

struct TaskList: View {
    let scope: TaskListing.Scope
    let title: String
    /// The project page's shared search, when the list is shown inside it.
    var controls: ProjectListControls? = nil

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @AppStorage("tasks.sortOrder") private var storedOrder = TaskSortOrder.defaultOrder.rawValue
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @State private var query = ""
    @State private var showsNewTask = false
    @State private var showsCompleted = false

    @Query(filter: #Predicate<UserTask> { $0.deletedAt == nil }) private var tasks: [UserTask]
    @Query(filter: #Predicate<Folder> { $0.deletedAt == nil && !$0.isArchived }) private var folders: [Folder]
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil && !$0.isArchived }, sort: \Project.title)
    private var projects: [Project]

    private var order: TaskSortOrder { TaskSortOrder(rawValue: storedOrder) ?? .defaultOrder }
    /// The search in use: the project page's when embedded, otherwise this list's own.
    private var activeQuery: String { controls?.query ?? query }
    private var canReorder: Bool { order == .manual && activeQuery.trimmingCharacters(in: .whitespaces).isEmpty }
    /// The project whose list this is, for the header.
    private var project: Project? {
        guard case .project(let id) = scope else { return nil }
        return projects.first { $0.id == id }
    }
    private var showsProject: Bool {
        if case .project = scope { false } else { true }
    }

    var body: some View {
        let split = TaskListing.split(TaskListing.matching(tasks, query: activeQuery), for: scope)
        let open = TaskListing.sorted(split.open, by: order)
        let completed = TaskListing.sorted(split.completed, by: .created)
        let folderChoices = folders.sorted { $0.pathName.localizedStandardCompare($1.pathName) == .orderedAscending }

        List(selection: Binding(get: { router.detail }, set: { router.show($0) })) {
            if let project {
                Section { ProjectHeader(project: project, theme: WorkspaceTheme(storedValue: storedTheme)) }
            }
            Section {
                ForEach(open) { task in
                    TaskRow(task: task, showsProject: showsProject, folders: folderChoices, projects: projects)
                        .tag(NavigationTarget.task(task.id))
                        .themedSelection(NavigationTarget.task(task.id), router: router)
                }
                .onMove(perform: canReorder ? { source, destination in
                    UndoStep.perform(String(localized: "Reorder Tasks"), undoManager: context.undoManager) {
                        TaskListing.move(open, fromOffsets: source, toOffset: destination)
                    }
                } : nil)
            }
            if !completed.isEmpty {
                Section(isExpanded: $showsCompleted) {
                    ForEach(completed) { task in
                        TaskRow(task: task, showsProject: showsProject, folders: folderChoices, projects: projects)
                            .tag(NavigationTarget.task(task.id))
                            .themedSelection(NavigationTarget.task(task.id), router: router)
                    }
                } header: {
                    Text("\(completed.count) completed")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .overlay { emptyState(isEmpty: open.isEmpty && completed.isEmpty) }
        .modifier(StandaloneListChrome(isEmbedded: controls != nil, query: $query, prompt: Text("Filter Tasks")) {
            toolbar
        })
        .navigationTitle(title)
        .sheet(isPresented: $showsNewTask) {
            NewTaskSheet(scope: scope) { task in router.show(.task(task.id)) }
        }
    }

    // MARK: - Empty states

    @ViewBuilder
    private func emptyState(isEmpty: Bool) -> some View {
        if isEmpty, activeQuery.trimmingCharacters(in: .whitespaces).isEmpty {
            ContentUnavailableView {
                Label(emptyTitle, systemImage: emptyImage)
            } description: {
                Text(emptyDescription)
            } actions: {
                if scope.acceptsNewTasks {
                    Button("New Task") { showsNewTask = true }
                        .buttonStyle(.borderedProminent)
                }
            }
        } else if isEmpty {
            ContentUnavailableView.search(text: activeQuery)
        }
    }

    private var emptyTitle: String {
        switch scope {
        case .all: String(localized: "No Tasks Yet")
        case .upcoming: String(localized: "Nothing Coming Up")
        case .overdue: String(localized: "Nothing Overdue")
        case .flagged: String(localized: "No Flagged Tasks")
        case .project, .folder, .tag: String(localized: "No Tasks Here")
        }
    }

    private var emptyImage: String {
        switch scope {
        case .overdue: "checkmark.circle"
        case .flagged: "flag"
        case .upcoming: "calendar"
        default: "checklist"
        }
    }

    private var emptyDescription: String {
        switch scope {
        case .all: String(localized: "Tasks are the things you mean to do. Make one with New Task, or turn a checklist item in a note into a task.")
        case .upcoming: String(localized: "Tasks due in the next 7 days show here. Give a task a due date to plan ahead.")
        case .overdue: String(localized: "You're all caught up: no task is past its due date.")
        case .flagged: String(localized: "Flag a task (right-click it) to keep it in view here.")
        case .project, .folder, .tag: String(localized: "Make a task here with New Task.")
        }
    }

    // MARK: - Toolbar

    /// The same items in every list: toolbars are fixed per screen.
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button("New Task", systemImage: "plus") { showsNewTask = true }
                .disabled(!scope.acceptsNewTasks)
                .help(scope.acceptsNewTasks ? "New Task" : "New tasks can't be overdue; make one in All Tasks")
        }
        ToolbarItem {
            Menu {
                Picker("Sort By", selection: $storedOrder) {
                    ForEach(TaskSortOrder.allCases) { order in
                        Text(order.displayName).tag(order.rawValue)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Label("Sort", systemImage: "arrow.up.arrow.down")
            }
            .help(order == .manual ? "Sorted manually: drag tasks to reorder them" : "Sort Tasks")
        }
    }
}

#Preview {
    // An in-memory store, as the tests use; previews never open the real one.
    if let container = try? CoreSchema.makeInMemoryContainer() {
        let context = container.mainContext
        let _ = [("Book the venue", TaskPriority.high, 1.0), ("Send invitations", .medium, 3.0), ("Order the cake", .low, -1.0)]
            .forEach { title, priority, days in
                context.insert(UserTask(title: title, dueDate: .now.addingTimeInterval(days * 86_400), priority: priority))
            }
        NavigationStack {
            TaskList(scope: .all, title: "All Tasks")
        }
        .modelContainer(container)
        .environment(AppRouter())
        .frame(width: 380, height: 300)
    }
}
