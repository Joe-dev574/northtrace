//
//  AppearancePane.swift
//  north_trace
//
//  Ported from Helix 1's Views/Settings/ThemePickerView.swift and ThemePickerRow.swift
//  (Phase 10, file 106): Settings ▸ Appearance, every theme as a card, chosen with one click
//  and applied at once in every window. Changes from Helix:
//  - The Mac's Settings window has room for the grid, so it's a tab of its own. Helix showed a
//    row in its settings sheet that opened the grid in a second sheet with a Done button.
//  - The cards are Design's `ThemeCard` (one shared preview; Helix had two copies).
//  - The choice is stored under `WorkspaceTheme.storageKey` and read with
//    `WorkspaceTheme(storedValue:)`, as everywhere else; Helix read a legacy key through
//    `fromLegacyRawValue`.
//  - It says that light or dark follows the Mac (NorthTrace never forces a colour scheme).
//

import Design
import SwiftUI

struct AppearancePane: View {
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let current = WorkspaceTheme(storedValue: storedTheme)
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.md) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Theme")
                        .font(.title3.weight(.semibold))
                    Text("Each theme has a light and a dark look. NorthTrace follows your Mac's appearance, set in System Settings ▸ Appearance.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: Spacing.md)], spacing: Spacing.md) {
                    ForEach(WorkspaceTheme.allCases) { theme in
                        ThemeCard(theme: theme, isSelected: theme == current) {
                            withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.75)) {
                                storedTheme = theme.rawValue
                            }
                        }
                    }
                }
            }
            .padding(Spacing.lg)
        }
    }
}
