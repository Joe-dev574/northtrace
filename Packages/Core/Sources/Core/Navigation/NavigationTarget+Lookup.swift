//
//  NavigationTarget+Lookup.swift
//  Core
//
//  Phase 4: finding the item a `NavigationTarget` points to, by its stable id. Nil when it's
//  gone (purged, or merged away by duplicate repair), so a screen shows "no longer available"
//  and the router forgets it, instead of reading a deleted model.
//

import Foundation
import SwiftData

extension NavigationTarget {

    /// The live item (Trash included: a trashed item opens read-only), or nil if it's gone.
    @MainActor
    public func record(in context: ModelContext) -> (any SyncedRecord)? {
        let id = id
        switch self {
        case .note: return first(FetchDescriptor<Note>(predicate: #Predicate { $0.id == id }), in: context)
        case .task: return first(FetchDescriptor<UserTask>(predicate: #Predicate { $0.id == id }), in: context)
        case .capture: return first(FetchDescriptor<Capture>(predicate: #Predicate { $0.id == id }), in: context)
        case .project: return first(FetchDescriptor<Project>(predicate: #Predicate { $0.id == id }), in: context)
        case .folder: return first(FetchDescriptor<Folder>(predicate: #Predicate { $0.id == id }), in: context)
        case .plan: return first(FetchDescriptor<BuildPlan>(predicate: #Predicate { $0.id == id }), in: context)
        case .issue: return first(FetchDescriptor<IssueLog>(predicate: #Predicate { $0.id == id }), in: context)
        case .decision: return first(FetchDescriptor<Decision>(predicate: #Predicate { $0.id == id }), in: context)
        case .release: return first(FetchDescriptor<Release>(predicate: #Predicate { $0.id == id }), in: context)
        case .constitution: return first(FetchDescriptor<Constitution>(predicate: #Predicate { $0.id == id }), in: context)
        }
    }

    @MainActor
    private func first<T: PersistentModel & SyncedRecord>(_ descriptor: FetchDescriptor<T>, in context: ModelContext) -> T? {
        var descriptor = descriptor
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first
    }
}
