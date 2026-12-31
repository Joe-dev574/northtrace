//
//  DesignTokens.swift
//  Design
//
//  Ported from Helix 1's DevUIFoundation.swift (Phase 1, file 8): the spacing and radius
//  scales and the card container. In Helix these were "Dev module only for now"; in
//  NorthTrace they're the app-wide tokens. Prefer them over inline `.padding(12)` literals.
//

import SwiftUI

// MARK: - Spacing

/// The 4-point spacing scale.
public nonisolated enum Spacing {
    /// 4pt: tight rhythm, badges, chip separators.
    public static let xs: CGFloat = 4
    /// 8pt: related siblings inside a group.
    public static let sm: CGFloat = 8
    /// 16pt: card interior padding, section body content.
    public static let md: CGFloat = 16
    /// 20pt: outer padding around a top-level surface.
    public static let lg: CGFloat = 20
    /// 24pt: section breaks in long-form editors.
    public static let xl: CGFloat = 24
}

// MARK: - Radii

/// The two-tier corner radius scale.
public nonisolated enum Radius {
    /// 10pt: chips, badges, small buttons.
    public static let chip: CGFloat = 10
    /// 12pt: cards, section containers, dialogs.
    public static let card: CGFloat = 12
}

// MARK: - Card container

extension View {
    /// The standard card: the theme's card fill with its hairline stroke, at the card radius.
    /// Callers add their own interior padding, because different cards want different insets.
    public func cardStyle(_ theme: WorkspaceTheme, radius: CGFloat = Radius.card) -> some View {
        background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(theme.surfaceColor(.card))
        )
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(theme.strokeColor, lineWidth: theme.strokeWidth)
        )
    }
}
