//
//  SidebarState.swift
//  north_trace
//
//  Phase 4 (files 47–53): what the sidebar itself remembers, apart from the router's
//  selection: which row is being renamed, and which folders and projects are open. Helix kept
//  the open folders as JSON in `@AppStorage` inside the tree; here it's one set for folders
//  and projects, kept in user defaults so the tree opens the same way next launch.
//  What the New window is making lives here too (`creating`, file 81), so the toolbar, the
//  empty Projects section and the rows' New Subfolder / New Folder in Project share it.
//

import Core
import Foundation
import Observation
import SwiftData
import SwiftUI

@MainActor @Observable
final class SidebarState {

    /// The folder or project whose name is being edited in place.
    var renaming: UUID?

    /// The New Project / New Folder window, while it's open.
    var creating: NewSidebarItem?

    /// Open folders and projects.
    private(set) var expanded: Set<UUID>

    @ObservationIgnored private let defaults: UserDefaults
    private static let expandedKey = "sidebar.expandedIDs"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        expanded = Set((defaults.stringArray(forKey: Self.expandedKey) ?? []).compactMap(UUID.init(uuidString:)))
    }

    func setExpanded(_ id: UUID, _ open: Bool) {
        guard expanded.contains(id) != open else { return }
        if open { expanded.insert(id) } else { expanded.remove(id) }
        defaults.set(expanded.map(\.uuidString), forKey: Self.expandedKey)
    }

    func expansion(of id: UUID) -> Binding<Bool> {
        Binding(get: { self.expanded.contains(id) }, set: { self.setExpanded(id, $0) })
    }

    // MARK: - Making folders and projects

    /// Opens the New Folder window: inside `parent`, in `project`, or at the top level.
    func newFolder(in parent: Folder? = nil, project: Project? = nil) {
        creating = .folder(parent: parent, project: project)
    }

    /// Opens the New Project window.
    func newProject() {
        creating = .project
    }
}
