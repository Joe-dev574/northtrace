//
//  PhoneRootView.swift
//  north_trace_iOS
//
//  The iPhone and iPad app's tabs: Today and Search (Phase 10c, read-only) and Capture (Phase
//  10b, file 113). The debug spike screens (Notes (Debug), Sync Spike) were removed at Phase
//  10c's wrap-up; the readers replace them. Spotlight (Phase 10d): this device's index is kept
//  in step by Core's `SpotlightIndexer`, and a tapped result switches to Search, which opens it.
//

import Core
import CoreSpotlight
import SwiftData
import SwiftUI

struct PhoneRootView: View {
    /// The tabs. A selection, so a Spotlight result can switch to Search (and the tab shown is
    /// the app's own state, journal #530).
    enum Section: Hashable { case today, search, capture }

    @Environment(\.modelContext) private var context
    @State private var tab = Section.today

    var body: some View {
        TabView(selection: $tab) {
            Tab("Today", systemImage: "sun.max", value: Section.today) {
                TodayPhoneScreen()
            }
            Tab("Search", systemImage: "magnifyingglass", value: Section.search, role: .search) {
                SearchPhoneScreen()
            }
            Tab("Capture", systemImage: "tray.and.arrow.down", value: Section.capture) {
                CaptureScreen()
            }
        }
        // Spotlight on this device (Phase 10d): kept in step, and a tapped result opens in Search.
        .task { spotlight.start(in: context) }
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            guard let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
                  let url = URL(string: identifier), let target = NavigationTarget(url: url) else { return }
            PhoneHandoff.shared.pending = target
            tab = .search
        }
    }
}

/// The phone's Spotlight indexer, one per process.
@MainActor private let spotlight = SpotlightIndexer()
