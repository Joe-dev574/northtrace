//
//  SidebarRow.swift
//  north_trace
//
//  Ported from Helix 1's SidebarItemRow.swift and TrashSidebarRow.swift (Phase 4, files 47–48,
//  merged: the same look, one row type). Every sidebar row: icon, name, count, and the drop
//  target when the row takes drops. Changes from Helix:
//  - Selection is the List's own, tagged with the row's `SidebarSection` and driven by the
//    router. Since Phase 10d it's drawn in the theme's tint (`themedSelection`), as Helix's
//    was, but without Helix's tap-gesture selection or its text vanishing into the pill.
//  - Text uses the system's sidebar styles, so it scales with Dynamic Type (Helix fixed the
//    Trash and Capture rows at 17 pt) and turns readable on the selection highlight by itself.
//  - No hover glow or scale; the drop highlight stays.
//  - Moves on drop are `SidebarDrop` (Core); the row only shows them.
//

import Core
import Design
import SwiftUI

struct SidebarRow: View {
    let section: SidebarSection
    let title: String
    let systemImage: String
    /// A colour the person picked (folders, projects, tags); nil for the theme's accent.
    var color: String?
    var badge: Int = 0

    @Environment(\.backgroundProminence) private var prominence
    @Environment(AppRouter.self) private var router

    var body: some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(iconStyle)
        }
        .badge(badge)
        .tag(section)
        .themedSelection(isSelected: router.section == section)
        .sidebarDropTarget(section)
    }

    /// The picked colour, except on the selection highlight, where it would sink into the
    /// accent fill and the system's on-highlight colour reads better.
    private var iconStyle: AnyShapeStyle {
        guard let color, prominence != .increased else { return AnyShapeStyle(.tint) }
        return AnyShapeStyle(Color(hex: color))
    }
}

extension SidebarRow {
    /// A fixed section's row, named and drawn by the section itself.
    init(_ section: SidebarSection, badge: Int = 0) {
        self.init(section: section, title: section.displayName ?? "", systemImage: section.systemImage, badge: badge)
    }
}
