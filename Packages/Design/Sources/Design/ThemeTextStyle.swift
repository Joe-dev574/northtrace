//
//  ThemeTextStyle.swift
//  Design
//
//  The theme's text colours as shape styles that stay readable on a selected row (Phase 10d,
//  Joseph's screenshots, 2026-11-29). A selected row in a Mac list is filled with the
//  system's accent colour and tells its contents so (`backgroundProminence == .increased`).
//  The system's `.primary` and `.secondary` turn white there; the theme's fixed colours
//  didn't, so a selected note's title and preview stayed dark on blue. These styles use the
//  theme's colour everywhere else, and the system's hierarchical style on a selected row.
//

import SwiftUI

public nonisolated struct ThemeTextStyle: ShapeStyle {
    public enum Level: Sendable { case primary, secondary, tertiary }

    let colour: Color
    let level: Level

    public func resolve(in environment: EnvironmentValues) -> AnyShapeStyle {
        guard environment.backgroundProminence == .increased else { return AnyShapeStyle(colour) }
        switch level {
        case .primary: return AnyShapeStyle(.primary)
        case .secondary: return AnyShapeStyle(.secondary)
        case .tertiary: return AnyShapeStyle(.tertiary)
        }
    }
}

public nonisolated extension WorkspaceTheme {
    /// The theme's text colour, or the system's on a selected row. Use with `foregroundStyle`.
    var primaryText: ThemeTextStyle { ThemeTextStyle(colour: primaryTextColor, level: .primary) }
    /// The theme's secondary text colour, or the system's on a selected row.
    var secondaryText: ThemeTextStyle { ThemeTextStyle(colour: secondaryTextColor, level: .secondary) }
    /// The theme's tertiary text colour, or the system's on a selected row.
    var tertiaryText: ThemeTextStyle { ThemeTextStyle(colour: tertiaryTextColor, level: .tertiary) }
}
