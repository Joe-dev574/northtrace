import Foundation
import SwiftData
import Testing
@testable import Core

struct ConstitutionTests {

    /// The Default's id is fixed, so two devices' copies merge instead of duplicating.
    @Test func defaultIDIsFixed() {
        #expect(Constitution.defaultID.uuidString == "4E54434F-4E53-4001-8000-000000000001")
    }

    @Test func ensureDefaultCreatesOnceAndSurvivesARename() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let first = try Constitution.ensureDefault(in: context)
        first.name = "My Mac rules"
        try context.save()

        let second = try Constitution.ensureDefault(in: context)
        #expect(second === first)
        #expect(second.isDefault)
        #expect(try context.fetchCount(FetchDescriptor<Constitution>()) == 1)
    }

    @Test func markingSharedClearsTheOthers() {
        let swift = Constitution(name: "Swift")
        let rust = Constitution(name: "Rust")
        let all = [swift, rust]
        Constitution.markShared(swift, among: all)
        Constitution.markShared(rust, among: all)
        #expect(!swift.isShared && rust.isShared)
        Constitution.markShared(nil, among: all)
        #expect(!rust.isShared)
    }

    /// Sync can leave two marked Shared; the most recently edited wins.
    @Test func severalSharedResolveToTheLatestEdit() {
        let older = Constitution(name: "older")
        let newer = Constitution(name: "newer")
        Constitution.markShared(older, among: [older])
        Constitution.markShared(newer, among: [newer])   // as if on another device
        older.updatedAt = Date(timeIntervalSince1970: 1)
        newer.updatedAt = Date(timeIntervalSince1970: 2)
        #expect(Constitution.resolvedShared(among: [older, newer]) === newer)
    }

    @Test func applyingGivesSharedThenThePlansOwnOrTheDefault() {
        let fallback = Constitution(name: "Default", id: Constitution.defaultID)
        let shared = Constitution(name: "Shared")
        let swift = Constitution(name: "Swift")
        Constitution.markShared(shared, among: [shared])
        let all = [fallback, shared, swift]

        #expect(Constitution.applying(to: swift, among: all).map(\.name) == ["Shared", "Swift"])
        #expect(Constitution.applying(to: nil, among: all).map(\.name) == ["Shared", "Default"])

        swift.moveToTrash()
        #expect(Constitution.applying(to: swift, among: all).map(\.name) == ["Shared", "Default"])
        // The plan's own Constitution is the Shared one: listed once.
        #expect(Constitution.applying(to: shared, among: all).map(\.name) == ["Shared"])
    }

    @Test func emptyMeansAllFourSectionsBlank() {
        let constitution = Constitution(name: "x")
        constitution.constraints = "  \n"
        #expect(constitution.isEmpty)
        constitution.techStack = "SwiftUI"
        #expect(!constitution.isEmpty)
    }
}
