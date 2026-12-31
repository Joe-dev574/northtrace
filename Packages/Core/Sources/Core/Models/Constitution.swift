//
//  Constitution.swift
//  Core
//
//  Ported from Helix 1's ProjectProfile.swift (Phase 2, file 17). Changes from Helix:
//  - Renamed to the name people see: Constitution. (The importer reads Helix's profiles.)
//  - The Default has a fixed, well-known id, so copies made on two devices merge, and it's
//    found by that id, never by its name. Helix seeded "Default" with a random id on every
//    device (audit 42C67375) and found it by the name "Default", so renaming it broke the
//    fallback.
//  - "Only one Shared" is a pure rule (`resolvedShared(among:)`): if sync leaves several
//    marked, the most recently edited wins. Helix relied on the editor alone and then picked
//    an arbitrary one.
//  - "Which Constitutions apply to a plan" is a pure rule here (`applying(to:among:)`); in
//    Helix it lived inside the connector.
//  - Dropped the old single-profile migration (`ensureBootstrap` cases 2–3, `loadOrCreate`)
//    and `markdown()` (used nowhere since the in-app AI was removed).
//  - `plans` arrived with BuildPlan (file 23); set through `BuildPlan.follow(_:)`.
//

import Design
import Foundation
import SwiftData

/// A Constitution: one stack's tech stack, conventions, preferred patterns and constraints,
/// which coding agents follow. One may be marked Shared; it applies to every plan together
/// with the plan's own Constitution (or the Default).
@Model
public nonisolated final class Constitution: SyncedRecord {
    public var id: UUID = UUID()
    /// Name shown in the picker. The Default may be renamed; it's found by `defaultID`.
    public var name: String = ""
    /// Applies to every plan, in addition to the plan's own. Set through `markShared(_:among:)`.
    public private(set) var isShared: Bool = false
    /// SF Symbol for the picker chip, or `nil` for none.
    public var iconName: String?
    /// `#RRGGBB` chip colour, or `nil` for the theme tint.
    public private(set) var colorHex: String?
    /// Language, frameworks, platforms and tools.
    public var techStack: String = ""
    /// Coding conventions to follow.
    public var conventions: String = ""
    /// Architectural patterns to prefer.
    public var preferredPatterns: String = ""
    /// Rules that must never be broken.
    public var constraints: String = ""
    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now
    public var deletedAt: Date?

    /// Plans that follow this Constitution.
    public internal(set) var plans: [BuildPlan]? = []

    public init(name: String, id: UUID = UUID()) {
        self.id = id
        self.name = name
    }

    /// `true` when all four sections are blank.
    public var isEmpty: Bool {
        [techStack, conventions, preferredPatterns, constraints]
            .allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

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

    // MARK: - The Default (a seed row with a fixed id)

    /// The Default Constitution's id, the same on every device, so copies merge by id.
    /// Written as bytes because `UUID(uuidString:)` is optional (no force unwrap).
    public nonisolated static let defaultID = UUID(uuid: (
        0x4E, 0x54, 0x43, 0x4F, 0x4E, 0x53, 0x40, 0x01,
        0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01
    ))

    public var isDefault: Bool { id == Constitution.defaultID }

    /// Creates the Default if it's missing. Safe to call on every launch; returns it.
    @discardableResult
    public static func ensureDefault(in context: ModelContext) throws -> Constitution {
        let id = defaultID
        var descriptor = FetchDescriptor<Constitution>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        if let existing = try context.fetch(descriptor).first {
            return existing
        }
        let seed = Constitution(name: String(localized: "Default", bundle: .module), id: defaultID)
        context.insert(seed)
        return seed
    }

    // MARK: - Shared

    /// Marks `constitution` as the Shared one (or clears Shared everywhere with `nil`),
    /// turning the flag off on every other Constitution in `all`.
    public static func markShared(_ constitution: Constitution?, among all: [Constitution]) {
        for other in all where other !== constitution && other.isShared {
            other.isShared = false
            other.touch()
        }
        if let constitution, !constitution.isShared {
            constitution.isShared = true
            constitution.touch()
        }
    }

    /// The Shared Constitution. If sync has left more than one marked, the most recently
    /// edited wins; items in the Trash never count.
    public static func resolvedShared(among all: [Constitution]) -> Constitution? {
        all.filter { $0.isShared && !$0.isInTrash }
            .max { $0.updatedAt < $1.updatedAt }
    }

    // MARK: - Which Constitutions apply

    /// The Constitutions that apply to a plan, in the order agents should read them: the Shared
    /// one first, then the plan's own (or the Default when it has none or it's in the Trash).
    /// A Constitution never appears twice.
    public static func applying(to planConstitution: Constitution?, among all: [Constitution]) -> [Constitution] {
        let live = all.filter { !$0.isInTrash }
        let chosen: Constitution? = {
            if let planConstitution, !planConstitution.isInTrash { return planConstitution }
            return live.first(where: \.isDefault)
        }()
        var result: [Constitution] = []
        if let shared = resolvedShared(among: live), shared !== chosen {
            result.append(shared)
        }
        if let chosen {
            result.append(chosen)
        }
        return result
    }
}
