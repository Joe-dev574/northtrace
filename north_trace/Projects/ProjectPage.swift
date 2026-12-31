//
//  ProjectPage.swift
//  north_trace
//
//  Ported from Helix 1's ProjectWorkspaceView.swift (Phase 7, file 83): a project's page, its
//  tasks, notes, issues and releases behind one segmented control, with one fixed toolbar
//  (segments, New, Sort, search). The lists are TaskList, NoteList, IssueList and
//  ProjectReleasesTimeline, embedded through `ProjectListControls` (file 82), so they read the
//  page's search and add no toolbar items of their own: switching segments never adds or
//  removes toolbar items, which crashes AppKit. Changes from Helix:
//  - Issues and Releases joined with the Dev screens (Phase 8, file 95). The chosen segment is
//    remembered for the window.
//  - Opening an item is the router's (`router.show`); Helix bound a `ContentItem`.
//  - New Note goes through `Note.makeNew` as one undo step, saved before the window keeps its
//    id; Helix set the note's fields directly, titled it "Untitled" and didn't save.
//  - The Sort menu sets what each kind of list already remembers (`tasks.sortOrder`,
//    `notes.sortOrder`, the issue list's Show Resolved and Tech Debt Only, the timeline's
//    order), so a list sorts and filters the same here and elsewhere.
//  - No ⌘T (it's Format ▸ Show Fonts) or ⌘N here: File ▸ New Note (⌘N) and New Task… (⇧⌘T)
//    are app-wide (`NewItemCommands`). Helix's ⌘T took Show Fonts away.
//  - The New button's help names what it makes in words from the String Catalog; Helix built
//    "New \(name)" from English segment names.
//  Dropped: Helix's ProjectsView.swift, the iPhone's Projects tab, which made projects on the
//  phone; the phone never edits (its screens come in Phases 10b and 10c).
//

import Core
import Design
import SwiftData
import SwiftUI

struct ProjectPage: View {
    let project: Project

    /// What the page shows. Stored for the window (`@SceneStorage`); never rename the raw values.
    enum Segment: String, CaseIterable, Identifiable {
        case tasks, notes, issues, releases

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .tasks: String(localized: "Tasks")
            case .notes: String(localized: "Notes")
            case .issues: String(localized: "Issues")
            case .releases: String(localized: "Releases")
            }
        }
    }

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @SceneStorage("projectPage.segment") private var storedSegment = Segment.tasks.rawValue
    @AppStorage("tasks.sortOrder") private var taskOrder = TaskSortOrder.defaultOrder.rawValue
    @AppStorage("notes.sortOrder") private var noteOrder = NoteSortOrder.defaultOrder.rawValue
    @AppStorage("issues.showsResolved") private var showsResolved = false
    @AppStorage("issues.techDebtOnly") private var techDebtOnly = false
    @AppStorage(ProjectReleasesTimeline.oldestFirstKey) private var releasesOldestFirst = false
    @State private var controls = ProjectListControls()
    @State private var showsNewTask = false
    @State private var showsNewIssue = false
    @State private var showsNewRelease = false

    private var segment: Segment { Segment(rawValue: storedSegment) ?? .tasks }

    var body: some View {
        Group {
            switch segment {
            case .tasks:
                TaskList(scope: .project(project.id), title: project.title, controls: controls)
            case .notes:
                NoteList(folder: nil, project: project, controls: controls)
            case .issues:
                IssueList(project: project, controls: controls)
            case .releases:
                ProjectReleasesTimeline(project: project, controls: controls) { showsNewRelease = true }
            }
        }
        .searchable(text: Bindable(controls).query, placement: .toolbar, prompt: Text("Search Project"))
        .navigationTitle(project.title)
        .toolbar { toolbar }
        .sheet(isPresented: $showsNewTask) {
            NewTaskSheet(scope: .project(project.id)) { task in
                storedSegment = Segment.tasks.rawValue
                router.show(.task(task.id))
            }
        }
        .sheet(isPresented: $showsNewIssue) {
            NewIssueSheet(project: project) { issue in
                storedSegment = Segment.issues.rawValue
                router.show(.issue(issue.id))
            }
        }
        .sheet(isPresented: $showsNewRelease) {
            NewReleaseSheet(project: project) { release in
                storedSegment = Segment.releases.rawValue
                router.show(.release(release.id))
            }
        }
    }

    // MARK: - Toolbar

    /// The same items on every segment; only the menus' contents follow it.
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Picker("Show", selection: $storedSegment) {
                ForEach(Segment.allCases) { segment in
                    Text(segment.displayName).tag(segment.rawValue)
                }
            }
            .pickerStyle(.segmented)
            .fixedSize()
        }
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button("New Task…", systemImage: "checklist") { showsNewTask = true }
                Button("New Issue…", systemImage: "ant.circle") { showsNewIssue = true }
                Button("New Release…", systemImage: "shippingbox") { showsNewRelease = true }
                Menu {
                    ForEach(NoteType.allCases) { type in
                        Button { addNote(type) } label: {
                            Label { Text(type.displayName); Text(type.formatHint) } icon: { Image(systemName: type.icon) }
                        }
                    }
                } label: {
                    Label("New Note", systemImage: "square.and.pencil")
                }
            } label: {
                Label("New", systemImage: "plus")
            } primaryAction: {
                switch segment {
                case .tasks: showsNewTask = true
                case .notes: addNote(.defaultType)
                case .issues: showsNewIssue = true
                case .releases: showsNewRelease = true
                }
            }
            .help(newHelp)
        }
        ToolbarItem {
            Menu {
                switch segment {
                case .tasks:
                    Picker("Sort Tasks By", selection: $taskOrder) {
                        ForEach(TaskSortOrder.allCases) { order in
                            Text(order.displayName).tag(order.rawValue)
                        }
                    }
                    .pickerStyle(.inline)
                case .notes:
                    Picker("Sort Notes By", selection: $noteOrder) {
                        ForEach(NoteSortOrder.allCases) { order in
                            Text(order.displayName).tag(order.rawValue)
                        }
                    }
                    .pickerStyle(.inline)
                case .issues:
                    Toggle("Show Resolved", systemImage: "checkmark.circle", isOn: $showsResolved)
                    Toggle("Tech Debt Only", systemImage: "exclamationmark.triangle", isOn: $techDebtOnly)
                case .releases:
                    Picker("Order", selection: $releasesOldestFirst) {
                        Text("Newest First").tag(false)
                        Text("Oldest First").tag(true)
                    }
                    .pickerStyle(.inline)
                }
            } label: {
                Label("Sort", systemImage: "arrow.up.arrow.down")
            }
            .help(sortHelp)
        }
    }

    private var newHelp: String {
        switch segment {
        case .tasks: String(localized: "New task in this project. Click the arrow for a note, issue or release instead.")
        case .notes: String(localized: "New note in this project. Click the arrow for a task or another kind of note.")
        case .issues: String(localized: "Log an issue in this project. Click the arrow for something else.")
        case .releases: String(localized: "New release of this project. Click the arrow for something else.")
        }
    }

    private var sortHelp: String {
        switch segment {
        case .tasks: String(localized: "Sort Tasks")
        case .notes: String(localized: "Sort Notes")
        case .issues: String(localized: "Show resolved issues, or only tech debt")
        case .releases: String(localized: "Order the timeline")
        }
    }

    // MARK: - Actions

    private func addNote(_ type: NoteType) {
        let note = UndoStep.perform(String(localized: "New Note"), undoManager: context.undoManager) {
            Note.makeNew(type: type, project: project, context: context)
        }
        // Saved first, so the note's identity is final before the window keeps it.
        try? context.save()
        storedSegment = Segment.notes.rawValue
        router.show(.note(note.id))
    }
}
