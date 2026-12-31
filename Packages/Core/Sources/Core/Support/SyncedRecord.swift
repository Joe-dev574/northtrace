//
//  SyncedRecord.swift
//  Core
//
//  New in NorthTrace (no Helix 1 file). The fields every synced model shares, so
//  links, duplicate repair, the importer and soft delete all work the same way.
//
//  Helix 1 was inconsistent here: Tag had no `id` (links used its name) and Folder had
//  no `updatedAt` (duplicate repair kept the oldest-created folder, not the newest edit).
//

import Foundation

/// A model that syncs through iCloud.
///
/// - `id`: stable across devices and the Helix 1 import; links point to it, never to titles.
/// - `createdAt` / `updatedAt`: `updatedAt` decides which copy wins when duplicates merge.
/// - `deletedAt`: soft delete. A delete sets it (and syncs, so the item disappears on every
///   device); Undo clears it on any device; marked items are purged after 7 days.
public nonisolated protocol SyncedRecord: AnyObject {
    var id: UUID { get }
    var createdAt: Date { get set }
    var updatedAt: Date { get set }
    var deletedAt: Date? { get set }
}

nonisolated extension SyncedRecord {

    /// `true` while the item is in the Trash (soft-deleted, not yet purged).
    /// Not called `isDeleted`: SwiftData already uses that name for "deleted from the context".
    public var isInTrash: Bool { deletedAt != nil }

    /// Records an edit. Call from every domain function that changes the item.
    public func touch(at date: Date = .now) {
        updatedAt = date
    }

    /// Soft delete: moves the item to the Trash on every device.
    public func moveToTrash(at date: Date = .now) {
        deletedAt = date
        updatedAt = date
    }

    /// Takes the item back out of the Trash.
    public func restore(at date: Date = .now) {
        deletedAt = nil
        updatedAt = date
    }
}
