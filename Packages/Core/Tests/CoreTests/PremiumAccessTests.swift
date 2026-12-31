import Testing
@testable import Core

/// Who has Premium (decisions B1FF71CD, A8390F18).
struct PremiumAccessTests {

    private let premium = PremiumAccess.Entitlement(productID: PremiumAccess.productID, isVerified: true)

    @Test func aVerifiedPurchaseUnlocks() {
        #expect(PremiumAccess.isPremium([premium]))
    }

    @Test func nothingBoughtStaysLocked() {
        #expect(!PremiumAccess.isPremium([]))
        #expect(!PremiumAccess.isPremium([.init(productID: "com.tnt.northTrace.other", isVerified: true)]))
    }

    @Test func anUnverifiedOrRefundedPurchaseDoesNotUnlock() {
        #expect(!PremiumAccess.isPremium([.init(productID: PremiumAccess.productID, isVerified: false)]))
        #expect(!PremiumAccess.isPremium([.init(productID: PremiumAccess.productID, isVerified: true, isRevoked: true)]))
        // A refunded copy beside a good one still unlocks.
        #expect(PremiumAccess.isPremium([.init(productID: PremiumAccess.productID, isVerified: true, isRevoked: true), premium]))
    }

    @Test func aDebugOverrideWinsEitherWay() {
        #expect(PremiumAccess.isPremium([], override: true))
        #expect(!PremiumAccess.isPremium([premium], override: false))
    }

    @Test func theProductIDNeverChanges() {
        // It's the App Store Connect product: changing it would lock out everyone who bought it.
        #expect(PremiumAccess.productID == "com.tnt.northTrace.premium")
    }
}
