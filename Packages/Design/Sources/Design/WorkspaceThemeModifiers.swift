//
//  WorkspaceThemeModifiers.swift
//  Design
//
//  The view modifiers that apply the active theme: `.workspaceSurface(_:)` (from Helix's
//  WorkspaceTheme.swift) and `.workspaceThemed(_:)` (Helix's HelixThemeModifier.swift,
//  Phase 1 file 6, merged here).
//
//  Dropped from Helix's scene modifier: `.preferredColorScheme` (NorthTrace always follows
//  the system) and the `.dynamicTypeSize(.xLarge ... )` floor, which overrode anyone who
//  had chosen smaller text.
//

import SwiftUI

/// Paints the background for a surface role in the theme the person chose.
private struct WorkspaceSurfaceModifier: ViewModifier {
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    let role: WorkspaceSurfaceRole

    func body(content: Content) -> some View {
        content.background(WorkspaceTheme(storedValue: storedTheme).surfaceColor(role))
    }
}

extension View {
    /// The active theme's background for a surface role. Use this instead of a hard-coded
    /// `.background()` anywhere a surface colour is needed.
    public func workspaceSurface(_ role: WorkspaceSurfaceRole) -> some View {
        modifier(WorkspaceSurfaceModifier(role: role))
    }

    /// Applies the theme's tint to a scene root. Every `WindowGroup` / `Window` / `Settings`
    /// root goes through this, so changing the theme updates every open window.
    public func workspaceThemed(_ theme: WorkspaceTheme) -> some View {
        tint(theme.tint)
    }
}
