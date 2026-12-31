//
//  OnboardingPresenter.swift
//  north_trace
//
//  When the Welcome to NorthTrace tour opens (Phase 10, file 109), replacing the
//  `hasSeenOnboarding` sheet in Helix 1's SpotlightIndexingRoot: once per Mac, the first time
//  a main window appears. Help ▸ Welcome to NorthTrace reopens it (`HelpCommands`).
//

import SwiftUI

/// Opens the tour the first time a main window appears on this Mac.
struct OnboardingPresenter: ViewModifier {
    @AppStorage(OnboardingView.seenKey) private var hasSeen = false
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.onAppear {
            guard !hasSeen else { return }
            // Marked seen as it opens, so a second restored window doesn't open it again.
            hasSeen = true
            openWindow(id: SceneID.welcome)
        }
    }
}
