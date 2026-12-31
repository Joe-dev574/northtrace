//
//  ProjectEntity.swift
//  north_trace
//
//  A NorthTrace project as Siri and Shortcuts see it (Phase 10b, file 114), so Open Project
//  takes a project picked from a list, not a name. Its id is the project's own UUID, which is
//  the same on every device and survives renaming. Helix 1's OpenProjectIntent took a typed
//  name and posted it in a notification, so a renamed project or a typo found nothing.
//

import AppIntents
import Core
import Foundation
import SwiftData

struct ProjectEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Project"
    static let defaultQuery = ProjectEntityQuery()

    var id: UUID
    @Property(title: "Title") var title: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }

    init(id: UUID, title: String) {
        self.id = id
        self.title = title
    }
}

struct ProjectEntityQuery: EntityStringQuery {
    func entities(for identifiers: [UUID]) async throws -> [ProjectEntity] {
        await Self.projects { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [ProjectEntity] {
        await Self.projects { _ in true }
    }

    func entities(matching string: String) async throws -> [ProjectEntity] {
        let words = string.lowercased().split(whereSeparator: \.isWhitespace)
        return await Self.projects { project in
            let title = project.title.lowercased()
            return words.allSatisfy { title.contains($0) }
        }
    }

    /// Live, unarchived projects that pass `include`, by title, read from the app's one
    /// context (a filter in memory: a project list is small).
    @MainActor
    private static func projects(_ include: (Project) -> Bool) -> [ProjectEntity] {
        guard let context = NorthTraceApp.mainContext else { return [] }
        let descriptor = FetchDescriptor<Project>(
            predicate: #Predicate { $0.deletedAt == nil && !$0.isArchived }, sortBy: [SortDescriptor(\.title)])
        return ((try? context.fetch(descriptor)) ?? [])
            .filter(include)
            .map { ProjectEntity(id: $0.id, title: $0.title) }
    }
}
