//
//  DecisionStatus.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 20). Changes from Helix:
//  - The cases are named after what people see: inEffect / replaced / withdrawn. Helix stored
//    "Active" / "Superseded" / "Revoked" but showed "In effect" / "Replaced" / "Withdrawn",
//    so its connector filters didn't accept the words people use. The importer maps
//    Active → inEffect, Superseded → replaced, Revoked → withdrawn.
//  - Translatable labels and explanations.
//

import Foundation

/// Whether a decision is still followed. Changing it never deletes or hides the decision.
public nonisolated enum DecisionStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    // Raw values are stored. Never rename them; DecisionStatusTests locks them.

    /// Decided and still followed. Every new decision starts here.
    case inEffect
    /// A newer decision took its place.
    case replaced
    /// Dropped, with nothing in its place.
    case withdrawn

    public static let defaultStatus = DecisionStatus.inEffect

    public var id: String { rawValue }

    /// Name shown everywhere in the app.
    public var displayName: String {
        switch self {
        case .inEffect:  String(localized: "In effect", bundle: .module)
        case .replaced:  String(localized: "Replaced", bundle: .module)
        case .withdrawn: String(localized: "Withdrawn", bundle: .module)
        }
    }

    /// One line under each option in the status menu.
    public var explanation: String {
        switch self {
        case .inEffect:  String(localized: "Decided and still followed. Every new decision starts here.", bundle: .module)
        case .replaced:  String(localized: "A newer decision took its place. Kept as history.", bundle: .module)
        case .withdrawn: String(localized: "Dropped, with nothing in its place. Kept as history.", bundle: .module)
        }
    }

    /// SF Symbol for list rows and detail headers.
    public var systemImage: String {
        switch self {
        case .inEffect:  "checkmark.seal.fill"
        case .replaced:  "arrow.triangle.2.circlepath"
        case .withdrawn: "xmark.seal"
        }
    }

    /// Accepts the stored value or the name people see, in any case ("Replaced", "in effect"),
    /// so the connector and search can use either. Returns `nil` for anything else.
    public init?(matching text: String) {
        let wanted = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let match = DecisionStatus.allCases.first(where: {
            $0.rawValue.caseInsensitiveCompare(wanted) == .orderedSame
                || $0.displayName.caseInsensitiveCompare(wanted) == .orderedSame
        }) else { return nil }
        self = match
    }
}
