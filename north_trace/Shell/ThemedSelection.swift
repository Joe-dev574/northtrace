//
//  ThemedSelection.swift
//  north_trace
//
//  The selection highlight in the theme's colour (Phase 10d, Joseph 2026-11-29: "define the
//  colour within the NorthTrace theme, not the system's"). A Mac list fills its selected row
//  with the accent colour from System Settings, and SwiftUI can't re-tint it, so each row
//  hides that fill (`listRowBackground`) and draws a pill in the theme's tint instead, as
//  Helix did. Unlike Helix, the list's own selection stays: arrow keys, VoiceOver's
//  "selected" and focus work as before (Helix set the selection in a tap gesture). The row
//  also tells its contents it isn't on a strong highlight (`backgroundProminence`), so text
//  keeps the theme's colours on the light pill; Helix's text turned near-white there.
//  `listRowBackground` alone doesn't hide the highlight of a List with a selection (Joseph's
//  check), so each row also switches off the drawing of its table's highlight
//  (`SystemHighlightOff`); the table still selects, only its fill is gone.
//

import AppKit
import Core
import Design
import SwiftUI

/// Finds the AppKit table behind the SwiftUI List this row sits in, and turns off its
/// selection fill. Selection, keyboard navigation and accessibility are unchanged.
private struct SystemHighlightOff: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { HighlightOffView() }
    func updateNSView(_ view: NSView, context: Context) { (view as? HighlightOffView)?.apply() }

    final class HighlightOffView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }

        func apply() {
            var view = superview
            while let current = view {
                if let table = current as? NSTableView {
                    if table.selectionHighlightStyle != .none { table.selectionHighlightStyle = .none }
                    return
                }
                view = current.superview
            }
        }
    }
}

private struct ThemedSelection: ViewModifier {
    let isSelected: Bool
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue

    func body(content: Content) -> some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        content
            .environment(\.backgroundProminence, .standard)
            .background(SystemHighlightOff())
            .listRowBackground(
                RoundedRectangle(cornerRadius: Radius.chip / 2, style: .continuous)
                    .fill(isSelected ? theme.tint.opacity(0.22) : .clear)
                    .padding(.horizontal, Spacing.xs + 2)
            )
    }
}

extension View {
    /// The theme's selection pill for a row in a list whose selection is the router's detail.
    func themedSelection(_ target: NavigationTarget, router: AppRouter) -> some View {
        modifier(ThemedSelection(isSelected: router.detail == target))
    }

    /// The theme's selection pill for a sidebar row.
    func themedSelection(isSelected: Bool) -> some View {
        modifier(ThemedSelection(isSelected: isSelected))
    }
}
