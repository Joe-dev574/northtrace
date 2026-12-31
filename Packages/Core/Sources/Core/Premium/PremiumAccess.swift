//
//  PremiumAccess.swift
//  Core
//
//  Who has Premium (Phase 10, new in NorthTrace; decisions B1FF71CD and A8390F18). The Mac
//  app is free. Premium is a one-time in-app purchase that unlocks the iPhone and iPad app on
//  every device signed in to the same Apple Account (Universal Purchase). This is the pure
//  rule; the StoreKit calls are in `PremiumTransactions`, and the price always comes from
//  StoreKit, never from here.
//
//  There's no unlock for test builds in shipped code. A debug build can force either answer
//  with a launch argument (`-NorthTracePremium YES` or `NO`), read only under `#if DEBUG` by
//  the app. PulseAnvil shipped a TestFlight auto-unlock in its Release builds; that can't
//  happen here, because no Release code path skips the entitlement.
//

import Foundation

public nonisolated enum PremiumAccess {
    /// The non-consumable in-app purchase, as set up in App Store Connect.
    public static let productID = "com.tnt.northTrace.premium"

    /// Debug builds only: the launch argument (and UserDefaults key) that forces an answer.
    public static let debugOverrideKey = "NorthTracePremium"

    /// What StoreKit says about one current entitlement, kept as plain facts so the rule can
    /// be tested without the App Store.
    public struct Entitlement: Equatable, Sendable {
        public var productID: String
        /// StoreKit verified the transaction's signature.
        public var isVerified: Bool
        /// The App Store refunded or revoked it (for example, after a refund).
        public var isRevoked: Bool

        public init(productID: String, isVerified: Bool, isRevoked: Bool = false) {
            self.productID = productID
            self.isVerified = isVerified
            self.isRevoked = isRevoked
        }
    }

    /// Whether the person has Premium: a verified, unrevoked entitlement to `productID`.
    /// `override` is a debug build's launch argument; pass `nil` in every other build.
    public static func isPremium(_ entitlements: [Entitlement], override: Bool? = nil) -> Bool {
        if let override { return override }
        return entitlements.contains { $0.productID == productID && $0.isVerified && !$0.isRevoked }
    }
}
