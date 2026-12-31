//
//  PremiumTransactions.swift
//  Core
//
//  The small StoreKit service behind Premium (Phase 10). It reads the current entitlements
//  into `PremiumAccess.Entitlement` facts and finishes every transaction the App Store sends,
//  so a purchase made on another device, a refund, or one interrupted by Ask to Buy is never
//  left unfinished. Buying and restoring happen in StoreKit's own views (`StoreView`, its
//  Restore Purchases button), which call the App Store directly.
//

import Design
import Foundation
import OSLog
import StoreKit

public nonisolated enum PremiumTransactions {

    /// The person's current entitlements, as facts for `PremiumAccess.isPremium(_:)`.
    public static func currentEntitlements() async -> [PremiumAccess.Entitlement] {
        var result: [PremiumAccess.Entitlement] = []
        for await verification in Transaction.currentEntitlements {
            result.append(entitlement(from: verification))
        }
        return result
    }

    /// The facts in one StoreKit result. An unverified transaction counts as not verified.
    public static func entitlement(from verification: VerificationResult<Transaction>) -> PremiumAccess.Entitlement {
        switch verification {
        case .verified(let transaction):
            return PremiumAccess.Entitlement(productID: transaction.productID, isVerified: true,
                                             isRevoked: transaction.revocationDate != nil)
        case .unverified(let transaction, let error):
            AppLog.premium.error("An unverified transaction for \(transaction.productID, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return PremiumAccess.Entitlement(productID: transaction.productID, isVerified: false)
        }
    }

    /// Finishes every transaction the App Store sends while the app runs. Start it once at
    /// launch; it runs until the app quits. Unverified transactions are finished too, so they
    /// aren't sent again, but they never give Premium.
    public static func listen() -> Task<Void, Never> {
        Task(priority: .background) {
            for await verification in Transaction.updates {
                let transaction = verification.unsafePayloadValue
                await transaction.finish()
                AppLog.premium.info("Finished a transaction for \(transaction.productID, privacy: .public)")
            }
        }
    }
}
