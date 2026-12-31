//
//  Tag+Picking.swift
//  Core
//
//  Ported from the rules inside Helix 1's TagPickerView.swift (Phase 5, file 65): choosing
//  tags for a note or task, and making a new one by name. Changes from Helix:
//  - Tagging goes through `addTag` / `removeTag`, which set both sides and touch the item.
//    Helix's picker edited the bound `tags` array directly: one side only, no edit date (so
//    another device's older tag list could win a sync conflict) and no undo step.
//  - A new name finds its tag in one place (`Tag.named(_:colorHex:in:)`), so every picker
//    reuses the same tag; Helix's check lived in the view.
//  - A tag in the Trash with the same name comes back instead of a second one being made:
//    `DuplicateRepair` would merge the two at the next launch anyway (live wins), so this
//    does at once, and visibly, what would otherwise happen later.
//

import Foundation
import SwiftData

/// A note or a task: something people put tags on.
public nonisolated protocol Taggable: AnyObject {
    var tags: [Tag]? { get }
    func addTag(_ tag: Tag)
    func removeTag(_ tag: Tag)
}

extension Note: Taggable {}
extension UserTask: Taggable {}

nonisolated extension Taggable {

    public func hasTag(_ tag: Tag) -> Bool {
        (tags ?? []).contains { $0 === tag }
    }

    /// Adds `tag`, or takes it off when the item already has it.
    public func toggleTag(_ tag: Tag) {
        if hasTag(tag) { removeTag(tag) } else { addTag(tag) }
    }

    /// The item's tags that aren't in the Trash, by name, for chips and lists.
    public var liveTags: [Tag] {
        (tags ?? []).filter { !$0.isInTrash }.sorted { $0.name < $1.name }
    }
}

extension Tag {

    /// The tag people mean when they type `name`: the live tag with that name; otherwise one
    /// in the Trash, brought back; otherwise a new tag with `colorHex`, inserted into
    /// `context`. Returns `nil` when the name is blank.
    ///
    /// Names compare in their stored form (`normalizedName`), so "Swift " finds "swift". When
    /// unmerged copies have synced in, the one `DuplicateRepair` will keep is used (the
    /// oldest, then the id), so the item isn't tagged with the copy that's about to go.
    public static func named(_ name: String, colorHex: String? = nil, in context: ModelContext) -> Tag? {
        let normalized = normalizedName(name)
        guard !normalized.isEmpty else { return nil }
        let matches = ((try? context.fetch(FetchDescriptor<Tag>(predicate: #Predicate { $0.name == normalized }))) ?? [])
            .sorted { lhs, rhs in
                if lhs.isInTrash != rhs.isInTrash { return !lhs.isInTrash }
                if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        if let found = matches.first {
            if found.isInTrash {
                found.restore()
                if colorHex != nil { found.setColor(hex: colorHex) }
            }
            return found
        }
        let tag = Tag(name: normalized, colorHex: colorHex)
        context.insert(tag)
        return tag
    }
}
