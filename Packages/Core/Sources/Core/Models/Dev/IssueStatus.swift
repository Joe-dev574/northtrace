//
//  IssueStatus.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 19). Changes from Helix: stored values match the case
//  names (Helix stored "Open", "Investigating", "Resolved"; the importer maps them), and it
//  has a translatable display name (Helix had none) and `nonisolated`.
//

import Foundation

/// Where an issue is: Open → Investigating → Resolved.
public nonisolated enum IssueStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    // Raw values are stored. Never rename them; IssueStatusTests locks them.

    /// Logged; nobody has started on it.
    case open
    /// Being diagnosed or reproduced.
    case investigating
    /// The cause was found and a fix applied.
    case resolved

    public static let defaultStatus = IssueStatus.open

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .open:          String(localized: "Open", bundle: .module)
        case .investigating: String(localized: "Investigating", bundle: .module)
        case .resolved:      String(localized: "Resolved", bundle: .module)
        }
    }

    /// SF Symbol for list rows and status badges.
    public var systemImage: String {
        switch self {
        case .open:          "exclamationmark.circle"
        case .investigating: "magnifyingglass.circle"
        case .resolved:      "checkmark.circle.fill"
        }
    }

    /// Open and Investigating both count as "still to do".
    public var isOpen: Bool { self != .resolved }
}
