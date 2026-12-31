//
//  NorthTraceIOSApp.swift
//  north_trace_iOS
//
//  Created by JWD on 11/14/26.
//

import Core
import Design
import OSLog
import SwiftData
import SwiftUI

@main
struct NorthTraceIOSApp: App {
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue

    /// The app's only store, opened once per process on first use. Every scene gets this
    /// container; nothing else creates one. (iOS runs one copy at a time, so there's no
    /// single-instance check here.)
    private static let store = NorthTraceStore.open()

    /// The store's main context, for Siri and Shortcuts actions (file 114), which run outside
    /// any view.
    static var mainContext: ModelContext? { store.container?.mainContext }

    /// Finishes every purchase transaction the App Store sends while the app runs (Premium).
    private static let transactions = PremiumTransactions.listen()

    init() {
        AppLog.app.info("NorthTrace launched")
        _ = Self.transactions
    }

    var body: some Scene {
        WindowGroup {
            Group {
                switch Self.store {
                case .ready(let container, _):
                    // Premium unlocks the app; without it, the Get Premium screen. The store
                    // still opens and syncs, so everything is there the moment it's unlocked.
                    PremiumGate { PhoneRootView() }
                        .modelContainer(container)
                        // Once per launch, whichever window comes first.
                        .task { LaunchWork.start(in: container.mainContext) }
                case .failed(let failure):
                    StoreUnavailableView(failure: failure)
                }
            }
            .workspaceThemed(WorkspaceTheme(storedValue: storedTheme))
        }
    }
}
