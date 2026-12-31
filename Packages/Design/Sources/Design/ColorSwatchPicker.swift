//
//  ColorSwatchPicker.swift
//  Design
//
//  A row of the palette's colours to pick from (Phase 7, file 81). Helix drew this row twice,
//  in NewProjectSheet and NewFolderSheet, with fixed 22-point circles and an unlocalized
//  "Default color" label, and the New Tag form had a third copy; NorthTrace has this one.
//  The symbols scale with Dynamic Type, and the chosen swatch is marked for VoiceOver too.
//

import SwiftUI

/// Picks a colour from `UserColorPalette`. With `allowsDefault`, the first choice is "Default"
/// (`nil`): the item shows the theme's tint.
public struct ColorSwatchPicker: View {
    @Binding var selection: HexColor?
    let allowsDefault: Bool

    public init(selection: Binding<HexColor?>, allowsDefault: Bool = true) {
        _selection = selection
        self.allowsDefault = allowsDefault
    }

    public var body: some View {
        HStack(spacing: Spacing.sm) {
            if allowsDefault {
                swatch(nil, name: String(localized: "Default", bundle: .module), symbol: "circle.dashed", color: .secondary)
            }
            ForEach(UserColorPalette.colors) { choice in
                swatch(choice.hex, name: choice.name, symbol: "circle.fill", color: Color(choice.hex))
            }
        }
    }

    private func swatch(_ hex: HexColor?, name: String, symbol: String, color: Color) -> some View {
        let isChosen = selection == hex
        return Button { selection = hex } label: {
            Image(systemName: isChosen ? "checkmark.circle.fill" : symbol)
                .font(.title2)
                .foregroundStyle(color)
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
