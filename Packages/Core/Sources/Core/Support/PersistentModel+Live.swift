//
//  PersistentModel+Live.swift
//  Core
//
//  Ported from Helix 1's HelixSchema.swift (Phase 2, file 30). Unchanged.
//

import SwiftData

nonisolated extension PersistentModel {
    /// `false` once the row has been deleted from, or detached by, its context. Reading any
    /// stored property of such a model traps ("backing data was detached from a context"). Both
    /// checks here are safe on a dead model, so call this first, for example in list rows that
    /// can redraw after the Trash is emptied.
    ///
    /// Not the same as `SyncedRecord.isInTrash`: an item in the Trash is still live.
    public var isLive: Bool { modelContext != nil && !isDeleted }
}
