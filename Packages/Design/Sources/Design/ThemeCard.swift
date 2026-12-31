//
//  ThemeCard.swift
//  Design
//
//  Ported from Helix 1's Views/Settings/ThemeWorkspacePreview.swift, WorkspaceThemeCard.swift
//  and the private ThemeCard in ThemePickerView.swift (Phase 10, file 106), merged: one card
//  that shows a theme's light and dark palettes side by side, as a tiny sidebar · list ·
//  detail workspace, whatever the Mac's own appearance. Changes from Helix:
//  - One preview instead of two near-copies (Helix drew it twice, at two sizes, with
//    different details).
//  - The preview draws shapes, not words, so it needs no fixed font sizes (Helix used 7-, 8-
//    and 9-point text). Its text bars use the palette's own text colours; Helix guessed black
//    on light and white on dark from an opacity.
//  - The card's text uses text styles and grows with Dynamic Type; corners and spacing come
//    from the tokens; the hover lift is skipped when Reduce Motion is on.
//  - VoiceOver reads the name, the light and dark names and the description, and whether
//    it's the chosen theme.
//  It replaces the Phase 1 ThemeGallery check, whose note said this picker would follow.
//

import SwiftUI

/// A selectable card for one theme: its light and dark palettes, its name and description.
public struct ThemeCard: View {
    let theme: WorkspaceTheme
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    public init(theme: WorkspaceTheme, isSelected: Bool, action: @escaping () -> Void) {
        self.theme = theme
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                ThemePreview(theme: theme)
                    .frame(height: 96)
                HStack(spacing: Spacing.sm) {
                    Circle().fill(theme.tint).frame(width: 10, height: 10)
                        .accessibilityHidden(true)
                    Text(theme.title)
                        .font(.headline)
                    Spacer(minLength: 0)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(theme.tint)
                            .accessibilityHidden(true)
                    }
                }
                Text(theme.ideName)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(theme.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2, reservesSpace: true)
            }
            .padding(Spacing.sm + Spacing.xs)
            .background(RoundedRectangle(cornerRadius: Radius.card + Spacing.xs, style: .continuous).fill(.regularMaterial))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.card + Spacing.xs, style: .continuous)
                    .strokeBorder(isSelected ? theme.tint : Color.secondary.opacity(0.15), lineWidth: isSelected ? 2 : 1)
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .scaleEffect(isHovered && !reduceMotion ? 1.015 : 1)
        .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.7), value: isHovered)
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(theme.title))
        .accessibilityValue(Text("\(theme.ideName). \(theme.subtitle)"))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// A theme's light and dark palettes side by side, each a tiny workspace: a sidebar with the
/// accent and three rows, a list with two cards, and a page of text.
public struct ThemePreview: View {
    let theme: WorkspaceTheme

    public init(theme: WorkspaceTheme) { self.theme = theme }

    public var body: some View {
        HStack(spacing: 0) {
            half(theme.lightPalette, label: Text("Light", bundle: .module))
            half(theme.darkPalette, label: Text("Dark", bundle: .module))
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
                .strokeBorder(Color.secondary.opacity(0.2), lineWidth: 1)
        )
        .accessibilityHidden(true)
    }

    private func half(_ palette: WorkspaceTheme.Palette, label: Text) -> some View {
        let text = Color(hex: palette.text)
        return HStack(spacing: 0) {
            // Sidebar: the accent, then three rows.
            VStack(alignment: .leading, spacing: 5) {
                Capsule().fill(Color(hex: palette.tint)).frame(height: 4)
                ForEach(0..<3, id: \.self) { _ in
                    Capsule().fill(Color(hex: palette.text2).opacity(0.6)).frame(height: 3)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 5)
            .padding(.top, 8)
            .frame(width: 30)
            .background(Color(hex: palette.sidebar))

            // List: two row cards.
            VStack(spacing: 4) {
                ForEach(0..<2, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 2).fill(Color(hex: palette.card)).frame(height: 14)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
            .padding(.top, 8)
            .frame(width: 40)
            .background(Color(hex: palette.chrome))

            // Page: a title and two lines of text.
            VStack(alignment: .leading, spacing: 5) {
                Capsule().fill(text.opacity(0.9)).frame(width: 34, height: 4)
                Capsule().fill(Color(hex: palette.text2).opacity(0.7)).frame(height: 3)
                Capsule().fill(Color(hex: palette.text3).opacity(0.7)).frame(width: 40, height: 3)
                Spacer(minLength: 0)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(hex: palette.canvas))
        }
        .overlay(alignment: .bottomTrailing) {
            label
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color(hex: palette.text2))
                .padding(.horizontal, Spacing.xs)
                .padding(.vertical, 1)
                .background(Color(hex: palette.canvas).opacity(0.9), in: Capsule())
                .padding(Spacing.xs)
        }
    }
}

#if DEBUG
#Preview {
    HStack {
        ThemeCard(theme: .xcode, isSelected: true) {}
        ThemeCard(theme: .dracula, isSelected: false) {}
    }
    .padding()
    .frame(width: 640)
}
#endif
