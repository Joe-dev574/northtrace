//
//  WorkspaceSurfaceRole.swift
//  Design
//
//  Ported from Helix 1 (Phase 1, file 4), unchanged apart from `public` and translatable titles.
//

import Foundation

/// A distinct layer of the NorthTrace window. Each role maps to a background colour in the
/// active `WorkspaceTheme`, giving the depth order canvas → sidebar → list → detail → elevated.
public nonisolated enum WorkspaceSurfaceRole: String, CaseIterable, Identifiable, Sendable {
    /// Outermost window background behind all panels.
    case canvas
    /// Left-hand navigation panel.
    case sidebar
    /// Middle content list (tasks, notes).
    case list
    /// Right-hand detail/editor pane.
    case detail
    /// Toolbar, inspector headers, and framing chrome.
    case chrome
    /// Popovers, sheets, and floating panels above the detail pane.
    case elevated
    /// Individual card surfaces within a list.
    case card
    /// List row backgrounds for zebra-striping or hover states.
    case row

    public var id: String { rawValue }

    /// Human-readable name used in the theme preview grid (translatable).
    public var title: String {
        switch self {
        case .canvas:   String(localized: "Canvas", bundle: .module)
        case .sidebar:  String(localized: "Sidebar", bundle: .module)
        case .list:     String(localized: "List", bundle: .module)
        case .detail:   String(localized: "Detail", bundle: .module)
        case .chrome:   String(localized: "Chrome", bundle: .module)
        case .elevated: String(localized: "Elevated", bundle: .module)
        case .card:     String(localized: "Card", bundle: .module)
        case .row:      String(localized: "Row", bundle: .module)
        }
    }
}
