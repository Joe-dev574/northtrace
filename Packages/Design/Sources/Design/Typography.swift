//
//  Typography.swift
//  Design
//
//  Ported from Helix 1's HelixTypography.swift (Phase 1, file 7).
//
//  The shared type scale. Use these instead of picking a `.font(...)` by hand for
//  headings and labels. Changes from Helix:
//  - Every style is built on a semantic text style, so it grows and shrinks with the
//    person's Dynamic Type setting. Helix used fixed sizes (10.5, 20, 16 pt) here and
//    in 47 other places, then forced the whole app larger to compensate.
//  - Names drop the `helix` prefix.
//

import SwiftUI

// MARK: - Font scale

extension Font {
    /// Sidebar / panel section labels, e.g. "OVERVIEW", "PROJECTS".
    public static var sectionHeader: Font {
        .caption.weight(.semibold)
    }

    /// Primary screen or panel title, e.g. "Today", "All Tasks".
    public static var screenTitle: Font {
        .title2.bold()
    }

    /// Secondary panel heading, e.g. inspector section labels.
    public static var subheading: Font {
        .title3.weight(.medium)
    }

    /// Card / row primary title.
    public static var cardTitle: Font {
        .system(.headline, design: .rounded, weight: .semibold)
    }
}

// MARK: - Themed text styles

extension View {
    /// Section header: small, semibold, upper case, tracked, in the theme's secondary colour.
    public func sectionHeaderStyle(_ theme: WorkspaceTheme) -> some View {
        font(.sectionHeader)
            .tracking(1.1)
            .textCase(.uppercase)
            .foregroundStyle(theme.secondaryText)
    }

    /// Screen title in the theme's primary text colour.
    public func screenTitleStyle(_ theme: WorkspaceTheme) -> some View {
        font(.screenTitle)
            .foregroundStyle(theme.primaryText)
    }

    /// Subheading in the theme's secondary text colour.
    public func subheadingStyle(_ theme: WorkspaceTheme) -> some View {
        font(.subheading)
            .foregroundStyle(theme.secondaryText)
    }

    /// Group label for a subsection inside a detail screen ("Notes", "Rationale", "Tasks").
    /// From Helix's DevUIFoundation (`helixSectionLabel`).
    public func sectionLabelStyle() -> some View {
        font(.subheadline.weight(.semibold))
    }

    /// The small upper-case label above a text field in a "New …" sheet.
    /// From Helix's DevUIFoundation (`helixFieldEyebrow`).
    public func fieldEyebrowStyle() -> some View {
        font(.caption.weight(.semibold))
            .textCase(.uppercase)
            .tracking(0.5)
    }
}
