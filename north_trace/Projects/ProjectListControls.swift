//
//  ProjectListControls.swift
//  north_trace
//
//  Ported from Helix 1's ProjectListControls.swift (Phase 7, file 82): what the project page
//  (file 83) shares with the lists it shows, so the page keeps one fixed toolbar. Embedded,
//  a task or note list reads the page's search text and adds no search field or toolbar of its
//  own; standing alone, it has both (`StandaloneListChrome`). A segment switch that swapped
//  toolbar items would crash AppKit ("Cannot unregister separator item"). Changes from Helix:
//  - Only the search text is shared. The sort orders and filters are already remembered for
//    each kind of list (`tasks.sortOrder`, `notes.sortOrder`, `issues.showsResolved`,
//    `issues.techDebtOnly`, `releases.oldestFirst`), so an embedded list sorts and filters as
//    it does elsewhere; Helix kept a second, unremembered copy of each here.
//

import Observation
import SwiftUI

/// The project page's search, read by the lists embedded in it.
@MainActor @Observable
final class ProjectListControls {
    var query = ""
}

/// A list's own search field and toolbar, used only when the list stands alone.
struct StandaloneListChrome<Items: ToolbarContent>: ViewModifier {
    let isEmbedded: Bool
    @Binding var query: String
    let prompt: Text
    @ToolbarContentBuilder let items: () -> Items

    func body(content: Content) -> some View {
        if isEmbedded {
            content
        } else {
            content
                .searchable(text: $query, placement: .toolbar, prompt: prompt)
                .toolbar(content: items)
        }
    }
}
