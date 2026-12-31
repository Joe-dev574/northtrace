//
//  ConstitutionEditingTests.swift
//  CoreTests
//
//  Making and editing a Constitution (Phase 9, file 103), and a plan task's details.
//

import Foundation
import SwiftData
import Testing
@testable import Core

@MainActor
struct ConstitutionEditingTests {

    @Test func aNewConstitutionNeedsANameAndNamesAreComparedWithoutCase() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        #expect(Constitution.makeNew(named: "  ", context: context) == nil)
        let swift = try #require(Constitution.makeNew(named: " Swift ", context: context))
        #expect(swift.name == "Swift")
        #expect(Constitution.isNameTaken("swift", among: [swift]))
        #expect(!Constitution.isNameTaken("swift", among: [swift], excluding: swift))
        swift.moveToTrash()
        #expect(!Constitution.isNameTaken("Swift", among: [swift]))
    }

    @Test func editsStampOnlyWhenSomethingChanged() {
        let constitution = Constitution(name: "Swift")
        let start = Date(timeIntervalSince1970: 1_000)
        constitution.updatedAt = start
        constitution.setText("", of: .constraints, at: .now)
        constitution.setIcon("  ", at: .now)
        #expect(constitution.updatedAt == start)
        constitution.setText("No Combine", of: .constraints, at: start.addingTimeInterval(60))
        #expect(constitution.text(of: .constraints) == "No Combine")
        #expect(constitution.updatedAt == start.addingTimeInterval(60))
        constitution.setIcon(" swift ", at: .now)
        #expect(constitution.iconName == "swift")
        constitution.setIcon("", at: .now)
        #expect(constitution.iconName == nil)
    }

    @Test func aPlanTasksBlankDetailsAreStoredAsNone() {
        let task = DevTask(title: "Write it")
        task.setDetails("  Soon \n")
        #expect(task.details == "Soon")
        task.setDetails(" ")
        #expect(task.details == nil)
    }
}
