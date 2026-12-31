//
//  CommandPalette.swift
//  north_trace
//
//  Ported from Helix 1's Views/CommandPalette/CommandPaletteView.swift (Phase 7, file 87;
//  split): the ⌘K window. Type to find an action, a place in the sidebar, or any project,
//  note, task or Dev record; ↑ ↓ to choose, Return to open, Esc to close. What it lists and in
//  what order is Core's `Palette` and `PaletteMatcher` (tested); what a row does is the
//  window's (`RootView`, through `choose`). Changes from Helix:
//  - The window hands back a `Palette.Destination`; Helix's took two callbacks and its host
//    deferred them with `DispatchQueue.main.async` so the next sheet could open.
//  - Text uses the system text styles and the theme; Helix fixed every size (10–16 points),
//    drew the selection in the system accent colour and fixed the window at 640 × 480.
//  - VoiceOver reads each row's kind from the String Catalog ("Note: Kitchen plan"); Helix
//    built "Action:", "Go to:" and the rest in English.
//  - The footer names the keys without the product name.
//

import Core
import Design
import SwiftData
import SwiftUI

struct CommandPalette: View {
    /// What the person chose; the window has already closed.
    let choose: (Palette.Destination) -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @State private var query = ""
    @State private var selection: Palette.Destination?
    @FocusState private var fieldFocused: Bool

    @Query(filter: #Predicate<Note> { $0.deletedAt == nil }) private var notes: [Note]
    @Query(filter: #Predicate<UserTask> { $0.deletedAt == nil }) private var tasks: [UserTask]
    @Query(filter: #Predicate<Project> { $0.deletedAt == nil }) private var projects: [Project]
    @Query(filter: #Predicate<BuildPlan> { $0.deletedAt == nil }) private var plans: [BuildPlan]
    @Query(filter: #Predicate<Decision> { $0.deletedAt == nil }) private var decisions: [Decision]
    @Query(filter: #Predicate<IssueLog> { $0.deletedAt == nil }) private var issues: [IssueLog]
    @Query(filter: #Predicate<Release> { $0.deletedAt == nil }) private var releases: [Release]

    private var results: [(group: Palette.Group, items: [Palette.Item])] {
        let items = Palette.items(notes: notes, tasks: tasks, projects: projects, plans: plans,
                                  decisions: decisions, issues: issues, releases: releases)
        return Palette.results(items, query: query)
    }

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        let results = results
        let rows = results.flatMap(\.items)
        VStack(spacing: 0) {
            HStack(spacing: Spacing.sm) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(theme.secondaryText)
                    .accessibilityHidden(true)
                TextField("Search", text: $query, prompt: Text("Type a command or search…"))
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($fieldFocused)
                    .onSubmit { open(selection ?? rows.first?.destination) }
                    .onKeyPress(.downArrow) { move(by: 1, in: rows); return .handled }
                    .onKeyPress(.upArrow) { move(by: -1, in: rows); return .handled }
                    .onKeyPress(.escape) { dismiss(); return .handled }
            }
            .padding(Spacing.md)
            Divider()
            ScrollViewReader { proxy in
                List {
                    ForEach(results, id: \.group) { result in
                        Section(result.group.displayName) {
                            ForEach(result.items) { item in
                                // A plain button, so VoiceOver and Full Keyboard Access can open a row
                                // (it was a tap gesture before the Phase 11 pass).
                                Button { open(item.destination) } label: {
                                    PaletteRow(item: item, isSelected: item.destination == selection, theme: theme)
                                        .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                .id(item.destination)
                                .onHover { if $0 { selection = item.destination } }
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .overlay {
                    if rows.isEmpty {
                        ContentUnavailableView.search(text: query)
                    }
                }
                .onChange(of: selection) { _, chosen in
                    if let chosen { proxy.scrollTo(chosen) }
                }
            }
            Divider()
            HStack(spacing: Spacing.md) {
                keyHint("↑↓", Text("Choose"))
                keyHint("↩", Text("Open"))
                keyHint("esc", Text("Close"))
                Spacer()
            }
            .font(.caption)
            .foregroundStyle(theme.secondaryText)
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
        }
        .frame(minWidth: 560, idealWidth: 640, minHeight: 360, idealHeight: 480)
        .workspaceSurface(.detail)
        .onAppear {
            fieldFocused = true
            selection = rows.first?.destination
        }
        .onChange(of: query) { selection = self.results.flatMap(\.items).first?.destination }
    }

    private func keyHint(_ key: String, _ label: Text) -> some View {
        HStack(spacing: Spacing.xs) {
            Text(verbatim: key)
                .monospaced()
                .padding(.horizontal, Spacing.xs)
                .background(RoundedRectangle(cornerRadius: Spacing.xs).fill(.quaternary))
                .accessibilityHidden(true)
            label
        }
    }

    private func move(by step: Int, in rows: [Palette.Item]) {
        guard !rows.isEmpty else { return }
        let current = rows.firstIndex { $0.destination == selection } ?? 0
        selection = rows[min(max(current + step, 0), rows.count - 1)].destination
    }

    private func open(_ destination: Palette.Destination?) {
        guard let destination else { return }
        dismiss()
        choose(destination)
    }
}

/// One row: its symbol, title, subtitle and, for actions, the menu shortcut.
private struct PaletteRow: View {
    let item: Palette.Item
    let isSelected: Bool
    let theme: WorkspaceTheme

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: item.systemImage)
                .frame(minWidth: Spacing.lg)
                .foregroundStyle(isSelected ? theme.tint : theme.secondaryTextColor)
            VStack(alignment: .leading, spacing: 0) {
                Text(item.title).lineLimit(1)
                if let subtitle = item.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(1)
                }
            }
            Spacer()
            if case .action(let action) = item.destination, let shortcut = action.shortcut {
                Text(verbatim: shortcut)
                    .font(.caption.monospaced())
                    .foregroundStyle(theme.secondaryText)
            }
        }
        .padding(.vertical, Spacing.xs / 2)
        .padding(.horizontal, Spacing.xs)
        .background(isSelected ? theme.tint.opacity(0.15) : Color.clear,
                    in: RoundedRectangle(cornerRadius: Radius.chip / 2, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    /// "Note: Kitchen plan. House." so VoiceOver says what kind of row it is.
    private var accessibilityLabel: Text {
        let subtitle = item.subtitle.map { ". \($0)" } ?? ""
        return Text("\(item.group.displayName): \(item.title)\(subtitle)")
    }
}
