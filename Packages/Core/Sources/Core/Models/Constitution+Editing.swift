//
//  Constitution+Editing.swift
//  Core
//
//  Making and editing a Constitution, first needed by the connector's write tools (Phase 9,
//  file 103; Helix 1 set ProjectProfile's fields straight from HelixConnectorDevTools). One
//  function per edit, each stamping the Constitution only when something changed.
//

import Foundation
import SwiftData

extension Constitution {

    /// The four sections a Constitution is made of, in screen order.
    public enum Section: CaseIterable, Sendable {
        case techStack
        case conventions
        case preferredPatterns
        case constraints
    }

    /// A new, empty Constitution named `name` (trimmed); `nil` for a blank name.
    @MainActor
    public static func makeNew(named name: String, context: ModelContext) -> Constitution? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let constitution = Constitution(name: trimmed)
        context.insert(constitution)
        return constitution
    }

    /// `true` when a live Constitution other than `excluded` already has `name` (any case).
    public static func isNameTaken(_ name: String, among all: [Constitution], excluding excluded: Constitution? = nil) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return all.contains {
            $0 !== excluded && !$0.isInTrash && $0.name.compare(trimmed, options: [.caseInsensitive]) == .orderedSame
        }
    }

    public func rename(to newName: String, at date: Date = .now) {
        guard newName != name else { return }
        name = newName
        touch(at: date)
    }

    public func text(of section: Section) -> String {
        switch section {
        case .techStack:         techStack
        case .conventions:       conventions
        case .preferredPatterns: preferredPatterns
        case .constraints:       constraints
        }
    }

    public func setText(_ value: String, of section: Section, at date: Date = .now) {
        guard value != text(of: section) else { return }
        switch section {
        case .techStack:         techStack = value
        case .conventions:       conventions = value
        case .preferredPatterns: preferredPatterns = value
        case .constraints:       constraints = value
        }
        touch(at: date)
    }

    /// Sets the SF Symbol for the picker chip, trimmed; blank clears it.
    public func setIcon(_ value: String, at date: Date = .now) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let stored: String? = trimmed.isEmpty ? nil : trimmed
        guard stored != iconName else { return }
        iconName = stored
        touch(at: date)
    }
}
