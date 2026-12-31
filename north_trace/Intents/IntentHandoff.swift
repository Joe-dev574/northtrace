//
//  IntentHandoff.swift
//  north_trace
//
//  Where a Siri or Shortcuts action asks the Mac app to go (Phase 10b, file 114). An intent
//  can't reach a window's router directly, so it leaves the destination here and the first
//  main window takes it (`RootView`). Replaces Helix 1's `.showToday` and `.openProject`
//  notifications, the second of which carried the project's *name* in `userInfo`.
//

import Core
import Observation

@MainActor
@Observable
final class IntentHandoff {
    static let shared = IntentHandoff()

    enum Destination: Equatable {
        /// A sidebar section: Today, or a project's page (`.project(id)`).
        case section(SidebarSection)
        /// An item, in its usual section (a note in Notes).
        case item(NavigationTarget)
    }

    /// Waiting for a window to show it; cleared by the window that does.
    var pending: Destination?

    /// Shows the waiting destination in `router` and clears it. Called by each main window as
    /// it appears and whenever a new one arrives, so the first window takes it.
    func deliver(to router: AppRouter) {
        guard let pending else { return }
        self.pending = nil
        switch pending {
        case .section(let section): router.select(section)
        case .item(let target): router.open(target)
        }
    }
}
