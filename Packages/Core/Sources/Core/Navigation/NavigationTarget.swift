//
//  NavigationTarget.swift
//  Core
//
//  Ported from Helix 1's HelixNotifications.swift and SidebarModels.swift (Phase 4, files 40
//  and 42). Something to open or drag (a note, a task, a plan …), always by id. Changes from
//  Helix:
//  - Opening an item is a typed value handed to the app's router (file 43), not a
//    notification carrying the id in `userInfo` (Helix's reader also accepted "a UUID or a
//    UUID string so older posters keep working").
//  - One link form for every kind, `northtrace://<kind>/<id>`; SyncResolver's note links use it.
//  - One drag payload that says what it carries. Helix declared three drag types
//    (`ProjectFolderDragPayload`, `ContentDragPayload`, `ContentDragItem`), used none of them,
//    and dragged bare id strings that every drop target had to look up as note or task.
//  Cross-window and system hand-offs (the open-editor handshake for outside edits) come back
//  as typed signals with the features that need them (Phases 5 and 9).
//

import CoreTransferable
import Foundation
import UniformTypeIdentifiers

public nonisolated enum NavigationTarget: Hashable, Codable, Sendable {
    case note(UUID)
    case task(UUID)
    case capture(UUID)
    case project(UUID)
    case folder(UUID)
    case plan(UUID)
    case issue(UUID)
    case decision(UUID)
    case release(UUID)
    case constitution(UUID)

    /// The kind of item, as it appears in links. Stored in links people keep: never rename.
    public enum Kind: String, CaseIterable, Codable, Sendable {
        case note, task, capture, project, folder, plan, issue, decision, release, constitution
    }

    public init(kind: Kind, id: UUID) {
        switch kind {
        case .note: self = .note(id)
        case .task: self = .task(id)
        case .capture: self = .capture(id)
        case .project: self = .project(id)
        case .folder: self = .folder(id)
        case .plan: self = .plan(id)
        case .issue: self = .issue(id)
        case .decision: self = .decision(id)
        case .release: self = .release(id)
        case .constitution: self = .constitution(id)
        }
    }

    public var kind: Kind {
        switch self {
        case .note: .note
        case .task: .task
        case .capture: .capture
        case .project: .project
        case .folder: .folder
        case .plan: .plan
        case .issue: .issue
        case .decision: .decision
        case .release: .release
        case .constitution: .constitution
        }
    }

    public var id: UUID {
        switch self {
        case .note(let id), .task(let id), .capture(let id), .project(let id), .folder(let id),
             .plan(let id), .issue(let id), .decision(let id), .release(let id), .constitution(let id):
            id
        }
    }

    // MARK: - Links

    /// The scheme of NorthTrace's in-app links.
    public static let linkScheme = "northtrace"

    /// The item's link: `northtrace://<kind>/<id>`. Renaming the item doesn't break it.
    public var url: URL? {
        URL(string: "\(Self.linkScheme)://\(kind.rawValue)/\(id.uuidString)")
    }

    /// The item a NorthTrace link points to; nil for any other link.
    public init?(url: URL) {
        guard url.scheme?.lowercased() == Self.linkScheme,
              let host = url.host()?.lowercased(), let kind = Kind(rawValue: host),
              let id = UUID(uuidString: url.lastPathComponent)
        else { return nil }
        self.init(kind: kind, id: id)
    }
}

// MARK: - Dragging

nonisolated extension UTType {
    /// A NorthTrace item being dragged (declared in the Mac app's Info.plist).
    public nonisolated static let northTraceItem = UTType(exportedAs: "com.tnt.northTrace.item")
}

nonisolated extension NavigationTarget: Transferable {
    public static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .northTraceItem)
    }
}
