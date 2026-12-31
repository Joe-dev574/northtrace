//
//  SearchList.swift
//  north_trace
//
//  Ported from Helix 1's Views/Search/SearchView.swift (Phase 7, file 86): the Search list
//  column, one search across every task and note. Which items match and their order are
//  Core's `SearchRanking` (tested); rows are TaskRow and NoteRow. Changes from Helix:
//  - Every word of the search counts, in any order, ignoring case and accents, in titles,
//    words, details, projects and tags; notes are searched by their words, not their stored
//    rich text (Helix's `content`).
//  - Selection is the router's (`router.show`); Helix bound a `ContentItem`.
//  - The search field has focus when the screen opens, and the search runs once typing pauses
//    (`.task(id:)`), with no hand-kept debounce task.
//  - Section headings have plural forms ("1 task"); Helix showed "Tasks (1)".
//  Dropped: the iOS branch (the phone's search comes in Phase 10c) and the fixed list widths.
//

import Core
import Design
import SwiftData
import SwiftUI

struct SearchList: View {
    @Environment(AppRouter.self) private var router
    @State private var query = ""
    /// The query the results are for: `query` once typing pauses.
    @State private var searched = ""
    @FocusState private var fieldFocused: Bool

    @Query(filter: #Predicate<UserTask> { $0.deletedAt == nil }) private var tasks: [UserTask]
    @Query(filter: #Predicate<Note> { $0.deletedAt == nil }) private var notes: [Note]
    @Query(filter: #Predicate<Folder> { $0.deletedAt == nil && !$0.isArchived }) private var folders: [Folder]
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil && !$0.isArchived }, sort: \Project.title)
    private var projects: [Project]

    var body: some View {
        let foundTasks = SearchRanking.tasks(tasks, query: searched)
        let foundNotes = SearchRanking.notes(notes, query: searched)
        let folderChoices = folders.sorted { $0.pathName.localizedStandardCompare($1.pathName) == .orderedAscending }

        List(selection: Binding(get: { router.detail }, set: { router.show($0) })) {
            if !foundTasks.isEmpty {
                Section {
                    ForEach(foundTasks) { task in
                        TaskRow(task: task, folders: folderChoices, projects: projects)
                            .tag(NavigationTarget.task(task.id))
                            .themedSelection(NavigationTarget.task(task.id), router: router)
                    }
                } header: {
                    Text("\(foundTasks.count) tasks")
                }
            }
            if !foundNotes.isEmpty {
                Section {
                    ForEach(foundNotes) { note in
                        NoteRow(note: note, showsFolder: true, folders: folderChoices, projects: projects)
                            .tag(NavigationTarget.note(note.id))
                            .themedSelection(NavigationTarget.note(note.id), router: router)
                    }
                } header: {
                    Text("\(foundNotes.count) notes")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .overlay {
            if searched.trimmingCharacters(in: .whitespaces).isEmpty {
                ContentUnavailableView {
                    Label("Find Anything", systemImage: "magnifyingglass")
                } description: {
                    Text("Type a few words to search every task and note: titles, text, details, projects and tags. Words can be in any order.")
                }
            } else if foundTasks.isEmpty && foundNotes.isEmpty {
                ContentUnavailableView.search(text: searched)
            }
        }
        .searchable(text: $query, placement: .toolbar, prompt: Text("Search Tasks and Notes"))
        .searchFocused($fieldFocused)
        .navigationTitle(SidebarSection.search.displayName ?? "")
        .onAppear { fieldFocused = true }
        // Restarted by each keystroke, so the search runs once typing pauses.
        .task(id: query) {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            searched = query
        }
    }
}
