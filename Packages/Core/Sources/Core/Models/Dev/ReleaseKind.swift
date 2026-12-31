//
//  ReleaseKind.swift
//  Core
//
//  Ported from Helix 1's Release.swift (Phase 2, file 27, split). Changes from Helix: stored
//  values match the case names (Helix stored "First Release", "Ready to Submit"; the importer
//  maps them) and the labels are translatable.
//

import Foundation

/// What kind of App Store version a release is. It picks the checklist and the suggested version.
public nonisolated enum ReleaseKind: String, Codable, CaseIterable, Identifiable, Sendable {
    // Raw values are stored. Never rename them; ReleaseKindTests locks them.
    case firstRelease
    case update
    case hotfix

    public static let defaultKind = ReleaseKind.update

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .firstRelease: String(localized: "First Release", bundle: .module)
        case .update:       String(localized: "Update", bundle: .module)
        case .hotfix:       String(localized: "Hotfix", bundle: .module)
        }
    }

    public var systemImage: String {
        switch self {
        case .firstRelease: "sparkles"
        case .update:       "arrow.up.circle"
        case .hotfix:       "bandage"
        }
    }
}

/// The part of a release's progress that's set by hand. App Review states and "Released" are
/// worked out from the submissions and the release date (`ReleaseStatus`).
public nonisolated enum ReleaseStage: String, Codable, CaseIterable, Identifiable, Sendable {
    // Raw values are stored. Never rename them; ReleaseKindTests locks them.
    case preparing
    case beta
    case readyToSubmit

    public static let defaultStage = ReleaseStage.preparing

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .preparing:     String(localized: "Preparing", bundle: .module)
        case .beta:          String(localized: "Beta", bundle: .module)
        case .readyToSubmit: String(localized: "Ready to Submit", bundle: .module)
        }
    }
}
