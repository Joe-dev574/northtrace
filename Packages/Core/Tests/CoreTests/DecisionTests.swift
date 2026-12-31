import Foundation
import SwiftData
import Testing
@testable import Core

struct DecisionTests {

    /// Helix's "Replaced" didn't say by what; the link was prose.
    @Test func replacingLinksBothDecisions() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let old = Decision(title: "Finish Helix first")
        let new = Decision(title: "NorthTrace gets its own container")
        context.insert(old)
        context.insert(new)

        old.replace(with: new)
        try context.save()
        #expect(old.status == .replaced && old.isRetired)
        #expect(old.replacedBy === new)
        #expect(new.replaces?.contains { $0 === old } == true)
        #expect(new.status == .inEffect)
    }

    @Test func withdrawingOrReinstatingClearsTheReplacement() {
        let old = Decision(title: "a")
        let new = Decision(title: "b")
        old.replace(with: new)
        old.reinstate()
        #expect(old.status == .inEffect && old.replacedBy == nil)
        #expect(new.replaces?.isEmpty == true)

        old.withdraw()
        #expect(old.status == .withdrawn && old.isRetired)
    }

    @Test func aDecisionCantReplaceItself() {
        let decision = Decision(title: "a")
        decision.replace(with: decision)
        #expect(decision.status == .inEffect && decision.replacedBy == nil)
    }

    @Test func linkingToAPlanSetsBothSidesAndStatusIsQueryable() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let plan = BuildPlan(title: "Sync")
        let decision = Decision(title: "CloudKit private DB")
        let retired = Decision(title: "old")
        context.insert(plan)
        context.insert(decision)
        context.insert(retired)
        decision.link(to: plan)
        retired.withdraw()
        try context.save()

        #expect(plan.decisions?.count == 1 && decision.plan === plan)
        let inEffect = DecisionStatus.inEffect.rawValue
        let found = try context.fetch(FetchDescriptor<Decision>(predicate: #Predicate { $0.statusRawValue == inEffect }))
        #expect(found.map(\.title) == ["CloudKit private DB"])
    }

    /// Purging a plan only unlinks its decisions; purging a newer decision only unlinks the older one.
    @Test func purgesUnlink() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let plan = BuildPlan(title: "p")
        let old = Decision(title: "old")
        let new = Decision(title: "new")
        context.insert(plan)
        context.insert(old)
        context.insert(new)
        old.link(to: plan)
        old.replace(with: new)
        try context.save()

        context.delete(plan)
        context.delete(new)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<Decision>()) == 1)
        #expect(old.plan == nil && old.replacedBy == nil)
    }

    @Test func searchCoversTitleRationaleAndAlternatives() {
        let decision = Decision(title: "Use SwiftData", rationale: "Syncs with CloudKit")
        decision.alternatives = "Core Data"
        #expect(decision.matches(query: "cloudkit"))
        #expect(decision.matches(query: "core data"))
        #expect(!decision.matches(query: "realm"))
        #expect(decision.matches(query: "cloudkit swiftdata"))   // words from two fields, any order
    }
}
