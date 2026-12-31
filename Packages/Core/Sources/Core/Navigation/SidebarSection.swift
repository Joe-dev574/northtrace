//
//  SidebarSection.swift
//  Core
//
//  Ported from Helix 1's `SidebarItem` in ContentView.swift (Phase 4, file 43). The sections
//  the sidebar can show. Changes from Helix:
//  - Projects, folders and tags are kept by id, not as live models, so a window can restore
//    them at launch (Helix restored only the fixed sections and dropped the rest).
//  - The stored form is one `Codable` value; no hand-written key table and no legacy
//    "home" key.
//  - Dropped: Help as a sidebar row that undid its own selection (Help is a menu command and
//    its own window, Phase 10) and Integrations (part of Settings, Phase 10). Calendar came back
//    in Phase 10d (decision 82EE471E).
//  - "Junk Drawer" is Capture.
//

import Foundation

public nonisolated enum SidebarSection: Hashable, Codable, Sendable {
    case today
    case allTasks
    case upcoming
    case overdue
    case flagged
    case capture
    case notes
    case search
    /// Apple Calendar's events beside the tasks due (Mac, Phase 10d).
    case calendar
    case trash
    // The Dev module (optional for people who don't build software).
    case devHome
    case plans
    case issues
    case decisions
    case techDebt
    case releases
    case project(UUID)
    case folder(UUID)
    case tag(UUID)

    /// Where a window opens when it has nothing to restore.
    public static let start = SidebarSection.today

    /// The section an item belongs to, for opening it from anywhere (a link, search, a capture
    /// just sorted). Notes and tasks open in their lists; a project opens as itself.
    public static func home(of target: NavigationTarget) -> SidebarSection {
        switch target {
        case .note: .notes
        case .task: .allTasks
        case .capture: .capture
        case .project(let id): .project(id)
        case .folder(let id): .folder(id)
        case .plan: .plans
        case .issue: .issues
        case .decision: .decisions
        case .release: .releases
        case .constitution: .devHome
        }
    }
}

// MARK: - Showing

nonisolated extension SidebarSection {

    /// The name of a fixed section; nil for a project, folder or tag (their own names show).
    public var displayName: String? {
        switch self {
        case .today: String(localized: "Today", bundle: .module)
        case .allTasks: String(localized: "All Tasks", bundle: .module)
        case .upcoming: String(localized: "Upcoming", bundle: .module)
        case .overdue: String(localized: "Overdue", bundle: .module)
        case .flagged: String(localized: "Flagged", bundle: .module)
        case .capture: String(localized: "Capture", bundle: .module)
        case .notes: String(localized: "Notes", bundle: .module)
        case .search: String(localized: "Search", bundle: .module)
        case .calendar: String(localized: "Calendar", bundle: .module)
        case .trash: String(localized: "Trash", bundle: .module)
        case .devHome: String(localized: "Dev Home", bundle: .module)
        case .plans: String(localized: "Build Plans", bundle: .module)
        case .issues: String(localized: "Issues", bundle: .module)
        case .decisions: String(localized: "Decisions", bundle: .module)
        case .techDebt: String(localized: "Tech Debt", bundle: .module)
        case .releases: String(localized: "Releases", bundle: .module)
        case .project, .folder, .tag: nil
        }
    }

    public var systemImage: String {
        switch self {
        case .today: "house"
        case .allTasks: "checklist"
        case .upcoming: "calendar"
        case .overdue: "exclamationmark.circle"
        case .flagged: "flag"
        case .capture: "tray.and.arrow.down"
        case .notes: "note.text"
        case .search: "magnifyingglass"
        case .calendar: "calendar.badge.clock"
        case .trash: "trash"
        case .devHome: "hammer"
        case .plans: "doc.text.magnifyingglass"
        case .issues: "ladybug"
        case .decisions: "checkmark.seal"
        case .techDebt: "wrench.and.screwdriver"
        case .releases: "shippingbox"
        case .project: "folder.fill.badge.gearshape"
        case .folder: "folder.fill"
        case .tag: "tag"
        }
    }
}
