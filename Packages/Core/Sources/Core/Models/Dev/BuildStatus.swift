//
//  BuildStatus.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 21). Changes from Helix:
//  - Cases and stored values match the stage names. Helix stored `draft` / `active` but
//    showed "Shaping" / "Building". The importer maps Draft → shaping, Active → building and
//    the other capitalised names to lower case.
//  - Dropped `tintColor` (colour names as text, used nowhere). Helix also had a second,
//    disagreeing stage-colour map in DevUIFoundation (`BuildStatus.tint`); NorthTrace has one,
//    in the Dev screens (Phase 8), because Core holds no colours.
//  - Translatable names and hints.
//  - The rules for moving between stages live on BuildPlan (file 23), where the plan's
//    sections decide whether a move is allowed.
//

import Foundation

/// A Build Plan's stage: Idea → Shaping → Building → Hardening → Shipped, with Paused on
/// the side.
public nonisolated enum BuildStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    // Raw values are stored. Never rename them; BuildStatusTests locks them.

    /// A rough idea, not yet written up.
    case idea
    /// Writing down what, why and "done when".
    case shaping
    /// Work underway.
    case building
    /// Testing and polish before shipping.
    case hardening
    /// On hold.
    case paused
    /// Done; the plan becomes a permanent record.
    case shipped

    public static let defaultStatus = BuildStatus.shaping

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .idea:      String(localized: "Idea", bundle: .module)
        case .shaping:   String(localized: "Shaping", bundle: .module)
        case .building:  String(localized: "Building", bundle: .module)
        case .hardening: String(localized: "Hardening", bundle: .module)
        case .paused:    String(localized: "Paused", bundle: .module)
        case .shipped:   String(localized: "Shipped", bundle: .module)
        }
    }

    /// One line on what it takes to move to the next stage.
    public var exitHint: String {
        switch self {
        case .idea:      String(localized: "Start shaping when you're ready to write down what and why.", bundle: .module)
        case .shaping:   String(localized: "Fill in What, Why and Done when to start building.", bundle: .module)
        case .building:  String(localized: "Finish the tasks, then move to Hardening to test and polish.", bundle: .module)
        case .hardening: String(localized: "Work through the hardening checklist, then ship.", bundle: .module)
        case .paused:    String(localized: "Resume when you're unblocked.", bundle: .module)
        case .shipped:   String(localized: "Reopen if more work turns up.", bundle: .module)
        }
    }

    /// Work is underway (Building or Hardening). Every "active plans" count uses this, so a
    /// plan never disappears from them on entering Hardening.
    public var isInProgress: Bool {
        self == .building || self == .hardening
    }

    /// SF Symbol for the sidebar and list rows.
    public var systemImage: String {
        switch self {
        case .idea:      "lightbulb"
        case .shaping:   "circle.dashed"
        case .building:  "circle.fill"
        case .hardening: "hammer.circle"
        case .paused:    "pause.circle"
        case .shipped:   "checkmark.circle.fill"
        }
    }

    /// Order for grouped lists, lowest first: what's closest to shipping comes first.
    public var sortPriority: Int {
        switch self {
        case .hardening: 0
        case .building:  1
        case .paused:    2
        case .shaping:   3
        case .idea:      4
        case .shipped:   5
        }
    }
}
