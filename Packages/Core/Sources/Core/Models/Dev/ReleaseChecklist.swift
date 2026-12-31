//
//  ReleaseChecklist.swift
//  Core
//
//  Ported from Helix 1's Release.swift (Phase 2, file 27, split). Changes from Helix: the item
//  has the shared SyncedRecord fields (Helix's had no dates) and ticks through `setDone`, which
//  touches the item and its release; the titles are translatable. Checklists keyed by the
//  Constitution's tech stack, and the connector tool that drafts one, come in Phase 8.
//

import Foundation
import SwiftData

/// One line of a release's App Store checklist.
@Model
public nonisolated final class ReleaseChecklistItem: SyncedRecord {
    public var id: UUID = UUID()
    public var title: String = ""
    public private(set) var isDone: Bool = false
    public var sortIndex: Int = 0
    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now
    public var deletedAt: Date?

    /// The release that owns this item. Set by `Release.addChecklistItem(_:)`.
    public internal(set) var release: Release?

    public init(title: String, sortIndex: Int = 0) {
        self.title = title
        self.sortIndex = sortIndex
    }

    public func setDone(_ done: Bool, at date: Date = .now) {
        guard done != isDone else { return }
        isDone = done
        touch(at: date)
        release?.touch(at: date)
    }
}

/// The starting checklist for each kind of release.
public nonisolated enum ReleaseChecklistTemplate {
    public static func titles(for kind: ReleaseKind) -> [String] {
        switch kind {
        case .firstRelease:
            [
                String(localized: "App ID and bundle ID registered", bundle: .module),
                String(localized: "App icon (all sizes)", bundle: .module),
                String(localized: "Screenshots for every required device size", bundle: .module),
                String(localized: "Name, subtitle, description and keywords", bundle: .module),
                String(localized: "Support URL and privacy policy URL", bundle: .module),
                String(localized: "App Privacy nutrition label", bundle: .module),
                String(localized: "Age rating", bundle: .module),
                String(localized: "Pricing and availability", bundle: .module),
                String(localized: "Export compliance answered", bundle: .module),
                String(localized: "Review notes (and demo account, if sign-in is needed)", bundle: .module),
                String(localized: "TestFlight build tested on device", bundle: .module),
            ]
        case .update:
            [
                String(localized: "Version and build number bumped", bundle: .module),
                String(localized: "What's New written", bundle: .module),
                String(localized: "Screenshots updated if the UI changed", bundle: .module),
                String(localized: "App Privacy label still accurate", bundle: .module),
                String(localized: "TestFlight regression pass", bundle: .module),
            ]
        case .hotfix:
            [
                String(localized: "Build number bumped", bundle: .module),
                String(localized: "Fix verified on TestFlight", bundle: .module),
                String(localized: "What's New written", bundle: .module),
                String(localized: "Request expedited review (optional)", bundle: .module),
            ]
        }
    }
}
