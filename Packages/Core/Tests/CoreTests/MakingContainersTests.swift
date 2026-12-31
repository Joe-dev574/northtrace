import Foundation
import SwiftData
import Testing
@testable import Core

@MainActor
struct MakingContainersTests {

    @Test func aNewProjectGoesLastWithItsColour() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let first = try #require(Project.makeNew(titled: "House", context: context))
        let second = try #require(Project.makeNew(titled: "  Garden ", colorHex: "#10B981", context: context))
        #expect(second.sortOrder == first.sortOrder + 1)
        #expect(second.title == "Garden" && second.colorHex == "#10B981")
        #expect(Project.makeNew(titled: "   ", context: context) == nil)
        #expect(Project.makeNew(titled: "Bad colour", colorHex: "blue", context: context)?.colorHex == nil)
    }

    @Test func aNewFolderGoesWhereItWasAskedFor() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let project = try #require(Project.makeNew(titled: "House", context: context))
        let top = try #require(Folder.makeNew(named: "Inbox", context: context))
        let inProject = try #require(Folder.makeNew(named: "Kitchen", colorHex: "#EF4444", project: project, context: context))
        let nested = try #require(Folder.makeNew(named: "Tiles", in: inProject, context: context))
        #expect(top.parent == nil && top.project == nil)
        #expect(inProject.project === project && inProject.colorHex == "#EF4444")
        #expect(nested.parent === inProject && nested.project === project)
        #expect(Folder.makeNew(named: "", context: context) == nil)
    }
}
