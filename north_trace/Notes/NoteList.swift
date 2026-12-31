//
//  NoteList.swift
//  north_trace
//
//  Ported from Helix 1's NoteListView.swift (Phase 5, file 68): the list column for Notes, a
//  folder and a project. Rows are NoteRow.swift; the rules (order, filter, preview, new note,
//  reordering) are `NoteListing` and `Note.makeNew` in Core. Changes from Helix:
//  - Selection is the router's (`router.show`); Helix bound a `ContentItem` and opened windows
//    from an NSEvent monitor watching for double-clicks (Open in a Window arrives with file 69).
//  - The toolbar is fixed: New Note (a menu of types) and Sort. Dragging to reorder is offered
//    only in Manual order with no filter, instead of Helix's "Custom Sort Required" alert after
//    the drag.
//  - The filter uses the stored words (`NoteListing.matching`), not the stored RTF.
//  - Every change (new note, reorder, the rows' menus) is one named undo step; Helix's
//    reorder saved and showed an English error.
//  - The rows get the folders and projects for their Move menus from here, once. Helix ran two
//    queries in every row.
//  - A project's notes show on its page (file 83), where the list reads the page's search and
//    adds no toolbar (`ProjectListControls`, file 82).
//  - A tag's notes show on its page (`TagPage`, Phase 11), picked out in memory.
//  Dropped: the focus filter (focus filters are dropped) and the haptic on reorder.
//  New Note is also File ▸ New Note (⌘N, `NewItemCommands`, Phase 11), which makes an unfiled
//  note of the default type, as the palette does.
//

import Core
import Design
import SwiftData
import SwiftUI

struct NoteList: View {
    /// The folder shown, or `nil` for every note.
    let folder: Folder?
    /// The project whose notes are shown (the project page, file 83), or `nil`.
    let project: Project?
    /// The tag whose notes are shown (the tag page, Phase 11), or `nil`.
    let tag: Core.Tag?
    /// The project page's shared search, when the list is shown inside it (file 82).
    let controls: ProjectListControls?

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @AppStorage("notes.sortOrder") private var storedOrder = NoteSortOrder.defaultOrder.rawValue
    @State private var query = ""

    @Query private var notes: [Note]
    @Query(filter: #Predicate<Folder> { $0.deletedAt == nil && !$0.isArchived })
    private var folders: [Folder]
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil && !$0.isArchived }, sort: \Project.title)
    private var projects: [Project]

    init(folder: Folder?, project: Project? = nil, tag: Core.Tag? = nil, controls: ProjectListControls? = nil) {
        self.folder = folder
        self.project = project
        self.tag = tag
        self.controls = controls
        if let projectID = project?.id {
            _notes = Query(filter: #Predicate<Note> { $0.deletedAt == nil && $0.project?.id == projectID })
        } else if let folderID = folder?.id {
            _notes = Query(filter: #Predicate<Note> { $0.deletedAt == nil && $0.folder?.id == folderID })
        } else {
            _notes = Query(filter: #Predicate<Note> { $0.deletedAt == nil })
        }
    }

    private var order: NoteSortOrder { NoteSortOrder(rawValue: storedOrder) ?? .defaultOrder }
    /// The search in use: the project page's when embedded, otherwise this list's own.
    private var activeQuery: String { controls?.query ?? query }
    /// The notes in this list: a tag's are picked out here, in memory, the way the task lists
    /// do (`TaskListing`), rather than in the query through the optional to-many `tags`.
    private var scoped: [Note] {
        guard let tagID = tag?.id else { return notes }
        return notes.filter { ($0.tags ?? []).contains { $0.id == tagID } }
    }
    private var shown: [Note] { NoteListing.sorted(NoteListing.matching(scoped, query: activeQuery), by: order) }
    private var canReorder: Bool { order == .manual && activeQuery.trimmingCharacters(in: .whitespaces).isEmpty }
    private var folderChoices: [Folder] {
        folders.sorted { $0.pathName.localizedStandardCompare($1.pathName) == .orderedAscending }
    }

    var body: some View {
        let shown = shown
        List(selection: Binding(get: { router.detail }, set: { router.show($0) })) {
            ForEach(shown) { note in
                NoteRow(note: note, showsFolder: folder == nil, folders: folderChoices, projects: projects)
                    .tag(NavigationTarget.note(note.id))
                    .themedSelection(NavigationTarget.note(note.id), router: router)
            }
            .onMove(perform: canReorder ? { source, destination in
                step(String(localized: "Reorder Notes")) {
                    NoteListing.move(shown, fromOffsets: source, toOffset: destination)
                }
            } : nil)
        }
        .scrollContentBackground(.hidden)
        .overlay { emptyState }
        .modifier(StandaloneListChrome(isEmbedded: controls != nil, query: $query, prompt: Text("Filter Notes")) {
            toolbar
        })
        .navigationTitle(project?.title ?? folder?.name ?? tag?.name ?? String(localized: "Notes"))
    }

    // MARK: - Empty states

    @ViewBuilder
    private var emptyState: some View {
        if tag != nil, scoped.isEmpty {
            ContentUnavailableView {
                Label("No Notes with This Tag", systemImage: "tag")
            } description: {
                Text("Give a note this tag in its inspector, or drag a note onto the tag in the sidebar.")
            }
        } else if notes.isEmpty {
            ContentUnavailableView {
                Label(folder == nil ? "No Notes Yet" : "No Notes in This Folder", systemImage: "note.text")
            } description: {
                Text(folder == nil
                     ? "Notes hold your writing: rich text with pictures, or Markdown. Make one with New Note."
                     : "Make a note here with New Note, or drag notes onto this folder in the sidebar.")
            } actions: {
                Button("New Note") { addNote(.defaultType) }
                    .buttonStyle(.borderedProminent)
            }
        } else if shown.isEmpty {
            ContentUnavailableView.search(text: activeQuery)
        }
    }

    // MARK: - Toolbar

    /// The same items whatever the list holds: toolbars are fixed per screen.
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                ForEach(NoteType.allCases) { type in
                    Button { addNote(type) } label: {
                        Label { Text(type.displayName); Text(type.formatHint) } icon: { Image(systemName: type.icon) }
                    }
                }
            } label: {
                Label("New Note", systemImage: "square.and.pencil")
            } primaryAction: {
                addNote(.defaultType)
            }
            .help(folder.map { String(localized: "New note in \($0.name). Click the arrow to choose its type.") }
                  ?? String(localized: "New note. Click the arrow to choose its type."))
        }
        ToolbarItem {
            Menu {
                Picker("Sort By", selection: $storedOrder) {
                    ForEach(NoteSortOrder.allCases) { order in
                        Text(order.displayName).tag(order.rawValue)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Label("Sort", systemImage: "arrow.up.arrow.down")
            }
            .help(order == .manual ? "Sorted manually: drag notes to reorder them" : "Sort Notes")
        }
    }

    // MARK: - Actions

    private func addNote(_ type: NoteType) {
        let note = step(String(localized: "New Note")) {
            let note = Note.makeNew(type: type, in: folder, project: project, context: context)
            // A note made on a tag's page has that tag.
            if let tag { note.addTag(tag) }
            return note
        }
        // Save first, so the note's identity is final before the window keeps it.
        try? context.save()
        router.show(.note(note.id))
    }

    @discardableResult
    private func step<Result>(_ name: String, _ change: () -> Result) -> Result {
        UndoStep.perform(name, undoManager: context.undoManager, change)
    }
}
