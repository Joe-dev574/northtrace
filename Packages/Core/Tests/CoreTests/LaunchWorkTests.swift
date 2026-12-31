import Foundation
import SwiftData
import Testing
@testable import Core

/// LaunchWork keeps process-wide state, so its tests run one at a time.
@Suite(.serialized)
struct LaunchWorkTests {

    @Test func launchWorkRunsOncePerProcess() throws {
        LaunchWork.resetForTesting()
        defer { LaunchWork.resetForTesting() }
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext

        #expect(LaunchWork.start(in: context, keepTidying: false))
        #expect(!LaunchWork.start(in: context, keepTidying: false))   // a second window
        let defaults = try context.fetch(FetchDescriptor<Constitution>()).filter(\.isDefault)
        #expect(defaults.count == 1)
    }

    @Test func launchMergesCopiesAndLeavesNothingToUndo() throws {
        LaunchWork.resetForTesting()
        defer { LaunchWork.resetForTesting() }
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        context.undoManager = UndoManager()
        let id = UUID()
        let one = Project(title: "App"), two = Project(title: "App")
        one.id = id
        two.id = id
        two.updatedAt = one.updatedAt.addingTimeInterval(60)
        context.insert(one)
        context.insert(two)
        try context.save()

        LaunchWork.start(in: context, keepTidying: false)
        #expect(try context.fetch(FetchDescriptor<Project>()).count == 1)
        #expect(context.undoManager?.canUndo == false)
    }

    // MARK: - The Welcome note (file 111)

    private func freshDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "LaunchWorkTests-\(UUID().uuidString)"))
    }

    private let mac = DeviceIdentity(id: "test-mac", name: "Test Mac")

    @Test func aNewLibraryOnTheMacGetsTheWelcomeNoteOnce() throws {
        LaunchWork.resetForTesting()
        defer { LaunchWork.resetForTesting() }
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let defaults = try freshDefaults()

        LaunchWork.start(in: context, keepTidying: false, welcomeNoteBy: mac, defaults: defaults)
        let notes = try context.fetch(FetchDescriptor<Note>())
        #expect(notes.map(\.id) == [WelcomeNote.id])
        #expect(notes.first?.type == .note)
        #expect(notes.first?.plainText.contains("NorthTrace Help") == true)

        // Moved to the Trash and purged, it doesn't come back on this Mac.
        try context.delete(#require(notes.first))
        try context.save()
        LaunchWork.resetForTesting()
        LaunchWork.start(in: context, keepTidying: false, welcomeNoteBy: mac, defaults: defaults)
        #expect(try context.fetchCount(FetchDescriptor<Note>()) == 0)
    }

    @Test func aLibraryWithNotesNeverGetsOne() throws {
        LaunchWork.resetForTesting()
        defer { LaunchWork.resetForTesting() }
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let trashed = Note(title: "Old", type: .note)
        context.insert(trashed)
        trashed.moveToTrash()
        try context.save()

        LaunchWork.start(in: context, keepTidying: false, welcomeNoteBy: mac, defaults: try freshDefaults())
        #expect(try context.fetch(FetchDescriptor<Note>()).map(\.title) == ["Old"])
    }

    @Test func theIPhoneNeverAddsOne() throws {
        LaunchWork.resetForTesting()
        defer { LaunchWork.resetForTesting() }
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext

        LaunchWork.start(in: context, keepTidying: false)
        #expect(try context.fetchCount(FetchDescriptor<Note>()) == 0)
    }

    @Test func theRuleAndTheBundledText() {
        #expect(WelcomeNote.shouldSeed(seededBefore: false, noteCount: 0))
        #expect(!WelcomeNote.shouldSeed(seededBefore: true, noteCount: 0))
        #expect(!WelcomeNote.shouldSeed(seededBefore: false, noteCount: 1))
        let text = WelcomeNote.text ?? ""
        #expect(!text.isEmpty, "Seeds/Welcome.md wasn't bundled")
        #expect(!text.hasPrefix("#"), "The note's title is shown above its text; don't repeat it")
    }
}
