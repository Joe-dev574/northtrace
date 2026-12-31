//
//  TagPage.swift
//  north_trace
//
//  A tag's page (Phase 11, journal #501): the tasks and notes with the tag, behind one
//  segmented control, with one fixed toolbar (segments, New, Sort, search), the way a
//  project's page works (`ProjectPage`, file 83). The lists are TaskList (its `.tag` scope)
//  and NoteList (its `tag:`), embedded through `ProjectListControls`, so they read the page's
//  search and add no toolbar items of their own. Something made here gets the tag. Until now
//  the sidebar's tag rows only took drops, and clicking one showed a placeholder; Helix's tags
//  had no page either.
//

import Core
import SwiftData
import SwiftUI

struct TagPage: View {
    let tag: Core.Tag

    /// What the page shows. Stored for the window (`@SceneStorage`); never rename the raw values.
    enum Segment: String, CaseIterable, Identifiable {
        case tasks, notes

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .tasks: String(localized: "Tasks")
            case .notes: String(localized: "Notes")
            }
        }
    }

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @SceneStorage("tagPage.segment") private var storedSegment = Segment.tasks.rawValue
    @AppStorage("tasks.sortOrder") private var taskOrder = TaskSortOrder.defaultOrder.rawValue
    @AppStorage("notes.sortOrder") private var noteOrder = NoteSortOrder.defaultOrder.rawValue
    @State private var controls = ProjectListControls()
    @State private var showsNewTask = false

    private var segment: Segment { Segment(rawValue: storedSegment) ?? .tasks }

    var body: some View {
        Group {
            switch segment {
            case .tasks:
                TaskList(scope: .tag(tag.id), title: tag.name, controls: controls)
            case .notes:
                NoteList(folder: nil, tag: tag, controls: controls)
            }
        }
        .searchable(text: Bindable(controls).query, placement: .toolbar, prompt: Text("Search Tag"))
        .navigationTitle(tag.name)
        .toolbar { toolbar }
        .sheet(isPresented: $showsNewTask) {
            NewTaskSheet(scope: .tag(tag.id)) { task in
                storedSegment = Segment.tasks.rawValue
                router.show(.task(task.id))
            }
        }
    }

    // MARK: - Toolbar

    /// The same items on both segments; only the menus' contents follow it.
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
                }
            }
            .help(segment == .tasks
                  ? String(localized: "New task with this tag. Click the arrow for a note instead.")
                  : String(localized: "New note with this tag. Click the arrow for a task or another kind of note."))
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
                }
            } label: {
                Label("Sort", systemImage: "arrow.up.arrow.down")
            }
            .help(segment == .tasks ? String(localized: "Sort Tasks") : String(localized: "Sort Notes"))
        }
    }

    // MARK: - Actions

    private func addNote(_ type: NoteType) {
        let note = UndoStep.perform(String(localized: "New Note"), undoManager: context.undoManager) {
            let note = Note.makeNew(type: type, context: context)
            note.addTag(tag)
            return note
        }
        // Saved first, so the note's identity is final before the window keeps it.
        try? context.save()
        storedSegment = Segment.notes.rawValue
        router.show(.note(note.id))
    }
}
