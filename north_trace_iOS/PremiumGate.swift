//
//  PremiumGate.swift
//  north_trace_iOS
//
//  The iPhone and iPad app's lock (Phase 10, decision B1FF71CD): the app itself for people
//  with Premium, the Get Premium screen for everyone else. StoreKit's
//  `currentEntitlementTask(for:)` follows the entitlement live, so a purchase, a restore, a
//  purchase on another device or a refund changes the screen without relaunching. Core's
//  `PremiumAccess` decides; this view only shows the answer.
//
//  Debug builds count as Premium unless launched with `-NorthTracePremium NO`, so the app can
//  be tried on a phone before the product exists in App Store Connect (the pattern of
//  PulseAnvil's decision 2DD6AD71). Release builds have no such path: they always ask StoreKit.
//

import Core
import Design
import OSLog
import StoreKit
import SwiftUI

struct PremiumGate<Content: View>: View {
    @ViewBuilder let content: Content

    private enum Access { case checking, locked, unlocked }
    @State private var access = Access.checking

    var body: some View {
        Group {
            switch access {
            case .checking:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .locked:
                GetPremiumView()
            case .unlocked:
                content
            }
        }
        .currentEntitlementTask(for: PremiumAccess.productID) { state in
            switch state {
            case .loading:
                break
            case .success(let verification):
                let entitlements = verification.map { [PremiumTransactions.entitlement(from: $0)] } ?? []
                access = PremiumAccess.isPremium(entitlements, override: Self.debugOverride) ? .unlocked : .locked
            case .failure(let error):
                // StoreKit couldn't answer (rare; entitlements are cached on the device). Keep
                // what was shown; on the first check, show Get Premium, whose Restore Purchases
                // asks the App Store again.
                AppLog.premium.error("Couldn't read the Premium entitlement: \(error.localizedDescription, privacy: .public)")
                if access == .checking {
                    access = PremiumAccess.isPremium([], override: Self.debugOverride) ? .unlocked : .locked
                }
            @unknown default:
                break
            }
        }
    }

    /// A debug build's answer: Premium unless `-NorthTracePremium NO`. `nil` (ask StoreKit) in
    /// every other build.
    private static var debugOverride: Bool? {
        #if DEBUG
        UserDefaults.standard.object(forKey: PremiumAccess.debugOverrideKey) as? Bool ?? true
        #else
        nil
        #endif
    }
}
