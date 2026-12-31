//
//  Project+Folder+Making.swift
//  Core
//
//  Making a project or folder from the New Project / New Folder window (Phase 7, file 81).
//  Helix's sheets handed the name and colour back to each caller, which made the item itself;
//  here one function each does it, tested. Changes from Helix:
//  - The name is trimmed and a blank one makes nothing; the colour goes through `setColor`,
//    which refuses anything that isn't valid `#RRGGBB`.
//  - A new project goes at the end of the list (`sortOrder`); Helix's went wherever the
//    query put a 0.
//  - A folder made inside another stays in that folder's project (`addSubfolder`), and one
//    made in a project is scoped to it (`addFolder`).
//

import Foundation
import SwiftData

extension Project {

    /// A new project at the end of the list, or `nil` for a blank title.
    @MainActor
    public static func makeNew(titled title: String, colorHex: String? = nil, context: ModelContext) -> Project? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let last = ((try? context.fetch(FetchDescriptor<Project>())) ?? []).map(\.sortOrder).max() ?? -1
        let project = Project(title: trimmed)
        project.sortOrder = last + 1
        context.insert(project)
        if let colorHex { project.setColor(hex: colorHex) }
        return project
    }
}

extension Folder {

    /// A new folder inside `parent` (in its project), or in `project`, or at the top level.
    /// `nil` for a blank name.
    @MainActor
    public static func makeNew(named name: String, colorHex: String? = nil, in parent: Folder? = nil,
                               project: Project? = nil, context: ModelContext) -> Folder? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let folder: Folder
        if let parent {
            folder = parent.addSubfolder(named: trimmed)
        } else if let project {
            folder = project.addFolder(named: trimmed)
        } else {
            folder = Folder(name: trimmed)
            context.insert(folder)
        }
        if let colorHex { folder.setColor(hex: colorHex) }
        return folder
    }
}
