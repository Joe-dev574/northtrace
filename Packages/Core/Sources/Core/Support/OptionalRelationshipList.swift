//
//  OptionalRelationshipList.swift
//  Core
//
//  Ported from Helix 1 unchanged (it was already written for iCloud, 2026-11-13).
//

import Foundation

// iCloud needs every to-many relationship optional (`[Note]? = []`), and a row synced
// from another device can arrive with the list still `nil`. Reading is plain Swift:
// `note.tags ?? []`. Removing is `list?.removeAll…` (nothing to remove from `nil`).
// Adding is the one case where optional chaining is wrong: `list?.append(x)` silently
// drops `x` when the list is `nil`, so `append` here creates the list instead.
extension Optional {

    /// Appends to an optional to-many relationship, creating it if it's `nil`.
    public nonisolated mutating func append<Element>(_ element: Element) where Wrapped == [Element] {
        switch self {
        case .some(var list):
            list.append(element)
            self = list
        case .none:
            self = [element]
        }
    }
}
