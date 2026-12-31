import Foundation
import SwiftData
import Testing
@testable import Core

@MainActor
struct DecisionListingTests {

    @Test func groupsNewestFirstAndHidesRetiredUntilAsked() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let old = try #require(Decision.makeNew(titled: "Core Data", context: context, at: Date(timeIntervalSince1970: 1_000)))
        let new = try #require(Decision.makeNew(titled: "SwiftData", context: context, at: Date(timeIntervalSince1970: 2_000)))
        let dropped = try #require(Decision.makeNew(titled: "Realm", context: context))
        let trashed = try #require(Decision.makeNew(titled: "Gone", context: context))
        old.replace(with: new)
        dropped.withdraw()
        trashed.moveToTrash()

        let current = DecisionListing.groups([old, new, dropped, trashed], showsRetired: false)
        #expect(current.inEffect.map(\.title) == ["SwiftData"])
        #expect(current.replaced.isEmpty && current.withdrawn.isEmpty)
        let all = DecisionListing.groups([old, new, dropped, trashed], showsRetired: true)
        #expect(all.replaced.map(\.title) == ["Core Data"] && all.withdrawn.map(\.title) == ["Realm"])
        #expect(new.liveReplaced.map(\.title) == ["Core Data"])
    }

    @Test func searchesEveryWordAndEditsStampOnce() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        #expect(Decision.makeNew(titled: " ", context: context) == nil)
        let decision = try #require(Decision.makeNew(titled: "Use SwiftData", rationale: "Sync with CloudKit", context: context))
        #expect(DecisionListing.groups([decision], showsRetired: false, query: "cloudkit swiftdata").inEffect.count == 1)
        #expect(DecisionListing.groups([decision], showsRetired: false, query: "realm").isEmpty)

        let earlier = Date(timeIntervalSince1970: 1_000), later = Date(timeIntervalSince1970: 2_000)
        decision.updatedAt = earlier
        decision.setAlternatives("Core Data, Realm", at: later)
        #expect(decision.updatedAt == later && decision.alternatives == "Core Data, Realm")
        decision.updatedAt = earlier
        decision.setAlternatives("Core Data, Realm", at: later)
        #expect(decision.updatedAt == earlier)
    }
}
