//
//  SidebarDropTarget.swift
//  north_trace
//
//  Ported from Helix 1's SidebarContentDrop.swift and the drop code in each sidebar row
//  (Phase 4, file 52). Makes a row a drop target for dragged NorthTrace items. Changes from
//  Helix:
//  - Items arrive as `NavigationTarget` (the one drag payload), not bare id strings each row
//    had to look up as a note and then as a task.
//  - What a drop does is `SidebarDrop` (Core, tested): one undo step, through the models' own
//    functions. Helix's `SidebarContentDrop` move functions were used nowhere, and each row
//    wrote its own move with different rules.
//  - Rows that take no drops get no drop target, so they never light up for a drop they'd
//    refuse (Helix's Today, Notes and All Tasks did).
//

import AppKit
import Core
import Design
import SwiftData
import SwiftUI

extension View {
    /// Takes dragged items when `section`'s row takes drops; otherwise leaves the view as it is.
    func sidebarDropTarget(_ section: SidebarSection) -> some View {
        modifier(SidebarDropTarget(section: section))
    }
}

private struct SidebarDropTarget: ViewModifier {
    let section: SidebarSection

    @Environment(\.modelContext) private var context
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        if SidebarDrop.takesDrops(section) {
            content
                .dropDestination(for: NavigationTarget.self) { targets, _ in
                    let moved = SidebarDrop.perform(targets, on: section, in: context)
                    if moved > 0 {
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
                    }
                    return moved > 0
                } isTargeted: { targeted in
                    withAnimation(.smooth(duration: 0.18)) { isTargeted = targeted }
                }
                .overlay {
                    if isTargeted {
                        RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
                            .strokeBorder(.tint, lineWidth: 2.0)
                            .padding(.horizontal, 3.5)
                        
                    }
                }
        } else {
            content
        }
    }
}
