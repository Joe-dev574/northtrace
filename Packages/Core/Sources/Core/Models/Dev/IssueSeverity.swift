//
//  IssueSeverity.swift
//  Core
//
//  Ported from Helix 1's IssueSeverity.swift + IssueSeverity+Ordering.swift, merged
//  (Phase 2, file 18). Changes from Helix:
//  - Ordering is the raw value (1 = most severe). Helix worked it out by matching the letter
//    chip, under a comment claiming the raw values were text that sorts badly; they were
//    numbers all along.
//  - One plain `defaultSeverity` (Medium) instead of a computed "middle of the cases".
//  - Translatable labels. The chip colours move to the Dev screens (Phase 8).
//  - The "severity, then newest" issue sort moves to IssueLog (file 26).
//

import Foundation

/// How serious an issue is. Stored as its number; lower numbers are more severe, so sorting by
/// the raw value lists the most severe first.
public nonisolated enum IssueSeverity: Int, Codable, CaseIterable, Identifiable, Sendable, Comparable {
    // Raw values are stored and match Helix 1's. Never renumber; IssueSeverityTests locks them.

    /// App-breaking or data loss. Fix now.
    case critical = 1
    /// A major bug, or a blocker for a workflow.
    case high = 2
    /// A standard bug. The default.
    case medium = 3
    /// Polish, minor or cosmetic.
    case low = 4

    public static let defaultSeverity = IssueSeverity.medium

    public var id: Int { rawValue }

    public static func < (lhs: IssueSeverity, rhs: IssueSeverity) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var displayName: String {
        switch self {
        case .critical: String(localized: "Critical", bundle: .module)
        case .high:     String(localized: "High", bundle: .module)
        case .medium:   String(localized: "Medium", bundle: .module)
        case .low:      String(localized: "Low", bundle: .module)
        }
    }

    /// One-letter shorthand on the row chip, so colour isn't the only signal.
    public var letter: String {
        switch self {
        case .critical: String(localized: "C", bundle: .module, comment: "Critical severity, one letter")
        case .high:     String(localized: "H", bundle: .module, comment: "High severity, one letter")
        case .medium:   String(localized: "M", bundle: .module, comment: "Medium severity, one letter")
        case .low:      String(localized: "L", bundle: .module, comment: "Low severity, one letter")
        }
    }

    /// SF Symbol for status chips.
    public var systemImage: String {
        switch self {
        case .critical: "flame.fill"
        case .high:     "arrow.up.circle.fill"
        case .medium:   "circle.fill"
        case .low:      "arrow.down.circle"
        }
    }
}
