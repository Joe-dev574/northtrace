//
//  SpotlightHandoff.swift
//  north_trace
//
//  A clicked Spotlight result (Phase 10d). On the Mac it arrives at the app as an activity to
//  continue, not at a window: a window's `.onContinueUserActivity` didn't hear it (Joseph's
//  test: the result showed but didn't open). The app delegate takes it and leaves the item in
//  `IntentHandoff`, which the first main window shows, as for Siri and Shortcuts; with no
//  window open, the next one shows it. The result's identifier is the item's link
//  (`SpotlightPlan`).
//

import AppKit
import Core
import CoreSpotlight

final class NorthTraceAppDelegate: NSObject, NSApplicationDelegate {

    func application(_ application: NSApplication, continue userActivity: NSUserActivity,
                     restorationHandler: @escaping ([any NSUserActivityRestoring]) -> Void) -> Bool {
        guard userActivity.activityType == CSSearchableItemActionType,
              let identifier = userActivity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
              let url = URL(string: identifier), let target = NavigationTarget(url: url) else { return false }
        MainActor.assumeIsolated {
            if case .project(let id) = target {
                IntentHandoff.shared.pending = .section(.project(id))
            } else {
                IntentHandoff.shared.pending = .item(target)
            }
            application.activate()
        }
        return true
    }

    /// A Dock click, or the second launch's hand-off, when every window is closed. SwiftUI
    /// doesn't open one on `activate()` alone. Miniaturized windows come back; otherwise the
    /// main window opens. Returning true means this method did it.
    func applicationShouldHandleReopen(_ application: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MainActor.assumeIsolated {
            guard !flag else { return }
            let miniaturized = application.windows.filter(\.isMiniaturized)
            if !miniaturized.isEmpty {
                for window in miniaturized { window.deminiaturize(nil) }
                return
            }
            MainWindowOpener.open()
        }
        return true
    }
}
