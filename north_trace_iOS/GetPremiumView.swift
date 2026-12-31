//
//  GetPremiumView.swift
//  north_trace_iOS
//
//  The Get Premium screen (Phase 10, decisions B1FF71CD and A8390F18), shown on iPhone and
//  iPad to people without Premium. App Review asks that it say plainly what Premium gives and
//  offer Restore Purchases; both are here. The product, its price (always StoreKit's, never
//  written in the app) and the Buy button are StoreKit's `StoreView`, and its Restore
//  Purchases button asks the App Store to sync. There's no free trial: the free Mac app is the
//  trial (decision A8390F18).
//

import Core
import Design
import StoreKit
import SwiftUI

struct GetPremiumView: View {
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    private var theme: WorkspaceTheme { WorkspaceTheme(storedValue: storedTheme) }

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.lg) {
                NorthTraceIconImage()

                VStack(spacing: Spacing.sm) {
                    Text("NorthTrace on iPhone and iPad")
                        .font(.title.bold())
                    Text("Take the notes, tasks and projects from your Mac with you.")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: Spacing.md) {
                    point("magnifyingglass", "Search and read everything you keep in NorthTrace on your Mac.")
                    point("sun.max", "See Today: what's due and what's late.")
                    point("square.and.pencil", "Capture an idea, issue, inspiration or note the moment it comes. It waits for you on the Mac.")
                    point("person.2", "Buy once: Premium unlocks every iPhone and iPad signed in to your Apple Account. The Mac app stays free.")
                }
                .frame(maxWidth: 520, alignment: .leading)
                .padding(Spacing.md)
                .cardStyle(theme)

                StoreView(ids: [PremiumAccess.productID])
                    .storeButton(.visible, for: .restorePurchases)
                    .frame(minHeight: 220)
                    .frame(maxWidth: 520)
            }
            .padding(Spacing.xl)
            .frame(maxWidth: .infinity)
        }
        .tint(theme.tint)
        .workspaceSurface(.canvas)
    }

    private func point(_ icon: String, _ text: LocalizedStringKey) -> some View {
        Label {
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: icon)
                .foregroundStyle(theme.tint)
        }
    }
}
