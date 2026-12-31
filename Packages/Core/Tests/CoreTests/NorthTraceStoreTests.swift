import Foundation
import SwiftData
import Testing
@testable import Core

struct NorthTraceStoreTests {

    private func context(unitTests: Bool = false, inMemory: Bool = false, sync: Bool = true) -> NorthTraceStore.LaunchContext {
        .init(isUnitTestHost: unitTests, inMemoryRequested: inMemory, wantsSync: sync)
    }

    /// Helix's unit-test host turned sync off but still opened the person's real data file.
    @Test func testsNeverGetTheRealStore() {
        #expect(NorthTraceStore.plan(for: context(unitTests: true)) == .inMemory)
        #expect(NorthTraceStore.plan(for: context(inMemory: true)) == .inMemory)
        #expect(NorthTraceStore.plan(for: context(unitTests: true, sync: false)) == .inMemory)
    }

    @Test func everyoneElseGetsTheRealStoreWithTheirSyncChoice() {
        #expect(NorthTraceStore.plan(for: context()) == .onDisk(syncs: true))
        #expect(NorthTraceStore.plan(for: context(sync: false)) == .onDisk(syncs: false))
    }

    @Test func theLaunchContextReadsTheTestHostAndSyncSetting() throws {
        let defaults = try #require(UserDefaults(suiteName: "NorthTraceStoreTests"))
        defaults.removePersistentDomain(forName: "NorthTraceStoreTests")

        let plain = NorthTraceStore.LaunchContext.current(environment: [:], arguments: [], defaults: defaults)
        #expect(plain == context())

        defaults.set(false, forKey: NorthTraceStore.syncEnabledKey)
        let hosted = NorthTraceStore.LaunchContext.current(
            environment: ["XCTestConfigurationFilePath": "/tmp/x"], arguments: [], defaults: defaults
        )
        #expect(hosted == context(unitTests: true, sync: false))
        defaults.removePersistentDomain(forName: "NorthTraceStoreTests")
    }

    #if DEBUG
    @Test func uiTestsAskForAnInMemoryStoreWithALaunchArgument() {
        let launched = NorthTraceStore.LaunchContext.current(
            environment: [:], arguments: ["NorthTrace", NorthTraceStore.inMemoryLaunchArgument], defaults: .standard
        )
        #expect(launched.inMemoryRequested)
    }
    #endif

    @Test func inMemoryOpenIsReadyAndNeverSyncs() throws {
        guard case .ready(let container, let status) = NorthTraceStore.open(for: context(unitTests: true)) else {
            Issue.record("The in-memory store should open")
            return
        }
        #expect(status == .runningTests)
        container.mainContext.insert(Tag(name: "swift"))
        try container.mainContext.save()
        #expect(try container.mainContext.fetchCount(FetchDescriptor<Core.Tag>()) == 1)
    }

    @Test func theSchemaListsEveryModelOnce() {
        let names = NorthTraceSchemaV1.models.map { String(describing: $0) }
        #expect(Set(names).count == names.count)
        #expect(names.count == CoreSchema.models.count)
    }

    @Test func aDeletedModelIsNotLive() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let tag = Tag(name: "gone")
        #expect(!tag.isLive)
        context.insert(tag)
        try context.save()
        #expect(tag.isLive)
        tag.moveToTrash()
        #expect(tag.isLive)
        context.delete(tag)
        try context.save()
        #expect(!tag.isLive)
    }
}
