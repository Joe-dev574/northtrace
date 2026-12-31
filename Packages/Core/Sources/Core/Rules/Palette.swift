//
//  Palette.swift
//  Core
//
//  Ported from Helix 1's CommandPaletteItem.swift and the filtering half of
//  CommandPaletteView.swift (Phase 7, file 87): what the command palette (⌘K) lists and in
//  what order, as values, tested without a screen. The window is the Mac app's
//  CommandPalette. Changes from Helix:
//  - One row type (`Item`) with a `Destination`: an action, a sidebar place, or an item by its
//    stable id (`NavigationTarget`). Helix had nine row structs and its own copy of the
//    sidebar's places, with English titles, a Calendar place for the dropped Calendar screen
//    and an "Apple Sync" place.
//  - Places come from `SidebarSection` (their names and symbols), so the palette and the
//    sidebar can't drift apart.
//  - Actions are the ones that exist: New Note, New Task, New Folder, New Project and (file 87b)
//    Today's Note. Helix also
//    offered Settings, Help and a theme cycle, which come with Phase 10, and showed ⌘N and ⌘T,
//    which weren't New Note and New Task on the Mac.
//  - Ties are broken by title, then id, so rows don't swap between redraws.
//  - Trashed items are left out, and so are archived projects; Helix listed trashed
//    Dev records.
//

import Foundation
import SwiftData

public nonisolated enum Palette {

    /// The palette's sections, in the order they're shown.
    public enum Group: Int, CaseIterable, Sendable, Comparable {
        case actions, places, projects, notes, tasks, plans, decisions, issues, releases

        /// Breaks score ties between groups (the app's own actions first).
        var boost: Int {
            switch self {
            case .actions: 200
            case .places: 150
            case .projects: 80
            case .notes, .tasks: 60
            case .plans: 40
            case .decisions, .issues, .releases: 30
            }
        }

        /// How many rows the group shows at most.
        public var limit: Int {
            switch self {
            case .actions, .places: 16
            case .notes, .tasks: 6
            case .projects, .plans, .decisions, .issues, .releases: 4
            }
        }

        public var displayName: String {
            switch self {
            case .actions: String(localized: "Actions", bundle: .module)
            case .places: String(localized: "Go To", bundle: .module)
            case .projects: String(localized: "Projects", bundle: .module)
            case .notes: String(localized: "Notes", bundle: .module)
            case .tasks: String(localized: "Tasks", bundle: .module)
            case .plans: String(localized: "Build Plans", bundle: .module)
            case .decisions: String(localized: "Decisions", bundle: .module)
            case .issues: String(localized: "Issues", bundle: .module)
            case .releases: String(localized: "Releases", bundle: .module)
            }
        }

        public static func < (lhs: Group, rhs: Group) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    /// Something the palette can do rather than open.
    public enum Action: String, CaseIterable, Sendable {
        case newNote, newTask, newFolder, newProject
        /// Opens (or starts) today's daily note (file 87b, Mac only).
        case todaysNote

        public var title: String {
            switch self {
            case .newNote: String(localized: "New Note", bundle: .module)
            case .newTask: String(localized: "New Task", bundle: .module)
            case .newFolder: String(localized: "New Folder", bundle: .module)
            case .newProject: String(localized: "New Project", bundle: .module)
            case .todaysNote: String(localized: "Today's Note", bundle: .module)
            }
        }

        public var systemImage: String {
            switch self {
            case .newNote: "square.and.pencil"
            case .newTask: "checklist"
            case .newFolder: "folder.badge.plus"
            case .newProject: "folder.badge.gearshape"
            case .todaysNote: "calendar.day.timeline.left"
            }
        }

        /// The key that does the same from the menus, where there is one.
        public var shortcut: String? {
            switch self {
            case .newNote: "⌘N"
            case .newTask: "⇧⌘T"
            case .newFolder: "⇧⌘N"
            case .newProject: "⌃⌘P"
            case .todaysNote: nil
            }
        }
    }

    /// Where a row leads.
    public enum Destination: Hashable, Sendable {
        case action(Action)
        case place(SidebarSection)
        case item(NavigationTarget)
    }

    /// One row.
    public struct Item: Identifiable, Hashable, Sendable {
        public let group: Group
        public let title: String
        public let subtitle: String?
        public let systemImage: String
        public let destination: Destination

        public var id: Destination { destination }

        /// What the query is matched against: the title, then the subtitle.
        var matchText: String { [title, subtitle ?? ""].joined(separator: " ") }
    }

    /// The places the palette can go to (projects, folders and tags come as items).
    public static let places: [SidebarSection] = [
        .today, .capture, .notes, .search, .calendar, .allTasks, .upcoming, .overdue, .flagged, .trash,
        .devHome, .plans, .issues, .decisions, .techDebt, .releases,
    ]

    // MARK: - Rows

    /// Every row the palette can show: actions, places, then live items, each kind in its own
    /// natural order (most recently changed first; projects in their sidebar order).
    @MainActor
    public static func items(notes: [Note], tasks: [UserTask], projects: [Project], plans: [BuildPlan],
                             decisions: [Decision], issues: [IssueLog], releases: [Release]) -> [Item] {
        var items = Action.allCases.map {
            Item(group: .actions, title: $0.title, subtitle: nil, systemImage: $0.systemImage, destination: .action($0))
        }
        items += places.map {
            Item(group: .places, title: $0.displayName ?? "", subtitle: nil, systemImage: $0.systemImage, destination: .place($0))
        }
        items += projects.filter { !$0.isInTrash && !$0.isArchived }.sorted(by: TodaySnapshot.sidebarOrder).map {
            Item(group: .projects, title: titled($0.title, else: String(localized: "Untitled Project", bundle: .module)),
                 subtitle: $0.phase ?? $0.subtitle, systemImage: "folder", destination: .item(.project($0.id)))
        }
        items += newestFirst(notes).map {
            Item(group: .notes, title: titled($0.title, else: String(localized: "Untitled Note", bundle: .module)),
                 subtitle: $0.project?.title ?? $0.folder?.name, systemImage: $0.type.icon, destination: .item(.note($0.id)))
        }
        items += newestFirst(tasks).map {
            Item(group: .tasks, title: titled($0.title, else: String(localized: "Untitled Task", bundle: .module)),
                 subtitle: $0.project?.title, systemImage: "checklist", destination: .item(.task($0.id)))
        }
        items += newestFirst(plans).map {
            Item(group: .plans, title: titled($0.title, else: String(localized: "Untitled Plan", bundle: .module)),
                 subtitle: $0.status.displayName, systemImage: "doc.text", destination: .item(.plan($0.id)))
        }
        items += newestFirst(decisions).map {
            Item(group: .decisions, title: titled($0.title, else: String(localized: "Untitled Decision", bundle: .module)),
                 subtitle: $0.status.displayName, systemImage: "bookmark.circle", destination: .item(.decision($0.id)))
        }
        items += newestFirst(issues).map {
            Item(group: .issues, title: titled($0.title, else: String(localized: "Untitled Issue", bundle: .module)),
                 subtitle: $0.severity.displayName, systemImage: "ant.circle", destination: .item(.issue($0.id)))
        }
        items += newestFirst(releases).map {
            Item(group: .releases, title: [$0.project?.title, $0.displayTitle].compactMap { $0 }.joined(separator: " "),
                 subtitle: $0.status.displayName, systemImage: "shippingbox", destination: .item(.release($0.id)))
        }
        return items
    }

    private static func titled(_ title: String, else fallback: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? fallback : title
    }

    private static func newestFirst<Record: SyncedRecord>(_ records: [Record]) -> [Record] {
        records.filter { !$0.isInTrash }.sorted { lhs, rhs in
            lhs.updatedAt != rhs.updatedAt ? lhs.updatedAt > rhs.updatedAt : lhs.id.uuidString < rhs.id.uuidString
        }
    }

    // MARK: - Results

    /// The rows matching `query`, grouped in display order, each group best first and cut to
    /// its limit. A blank query shows each group's first rows in their own order.
    public static func results(_ items: [Item], query: String) -> [(group: Group, items: [Item])] {
        let scored = items.compactMap { item in
            PaletteMatcher.score(item.matchText, query: query).map { (item: item, score: $0 + item.group.boost) }
        }
        return Group.allCases.compactMap { group in
            let rows = scored.filter { $0.item.group == group }
            let ordered = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? rows.map(\.item)
                : rows.sorted { lhs, rhs in
                    if lhs.score != rhs.score { return lhs.score > rhs.score }
                    let byTitle = lhs.item.title.localizedStandardCompare(rhs.item.title)
                    if byTitle != .orderedSame { return byTitle == .orderedAscending }
                    return String(describing: lhs.item.destination) < String(describing: rhs.item.destination)
                }.map(\.item)
            let shown = Array(ordered.prefix(group.limit))
            return shown.isEmpty ? nil : (group, shown)
        }
    }
}
