//
//  Tag.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 10). Changes from Helix:
//  - A stable `id` plus the shared SyncedRecord fields (Helix's Tag had no id).
//  - Name normalisation lives in one function, used by init and rename, so a rename
//    can't store "Swift" next to "swift".
//  - `colorHex` is stored in the strict `#RRGGBB` form (invalid input is dropped).
//  - `notes` arrived with Note (file 14) and `tasks` with UserTask (file 15).
//

import Design
import Foundation
import SwiftData

/// A label that can be applied to tasks and notes.
///
/// The normalised name is the tag's identity for people: "Swift" and "swift" are the same
/// tag. The store can't enforce that (iCloud forbids `@Attribute(.unique)`), so pickers
/// reuse an existing tag and `DuplicateRepair` merges any duplicates that sync in.

// MARK: - Tag

@Model
public nonisolated final class Tag: SyncedRecord {
    public var id: UUID = UUID()
    /// Lower-cased, trimmed name. Set it through `rename(to:)`.
    public private(set) var name: String = ""
    /// `#RRGGBB` chip colour, or `nil` for the default.
    public private(set) var colorHex: String?
    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now
    public var deletedAt: Date?

    /// Notes carrying this tag. Set through `Note.addTag(_:)` / `removeTag(_:)`.
    public internal(set) var notes: [Note]? = []
    /// Tasks carrying this tag. Set through `UserTask.addTag(_:)` / `removeTag(_:)`.
    public internal(set) var tasks: [UserTask]? = []

    public init(name: String, colorHex: String? = nil) {
        self.name = Tag.normalizedName(name)
        self.colorHex = colorHex.flatMap(HexColor.init)?.string
    }

    /// The form every tag name is stored in: trimmed and lower-cased.
    public nonisolated static func normalizedName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public func rename(to newName: String) {
        name = Tag.normalizedName(newName)
        touch()
    }

    /// Sets the chip colour. Invalid hex is ignored (returns `false`) rather than stored.
    @discardableResult
    public func setColor(hex: String?) -> Bool {
        guard let hex else {
            colorHex = nil
            touch()
            return true
        }
        guard let valid = HexColor(hex) else { return false }
        colorHex = valid.string
        touch()
        return true
    }
}
