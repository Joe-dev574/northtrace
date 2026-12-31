import Foundation
import SwiftData
import Testing
@testable import Core

struct DevTaskTests {

    @Test func completingSetsAndReopeningClearsTheDate() {
        let task = DevTask(title: "Write tests")
        let done = Date(timeIntervalSince1970: 7_000)
        task.complete(at: done)
        #expect(task.isCompleted && task.completedAt == done && task.updatedAt == done)
        task.reopen()
        #expect(!task.isCompleted && task.completedAt == nil)
    }

    @Test func promotingLinksBothSidesAndCopiesTitleAndCompletion() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let devTask = DevTask(title: "Ship onboarding")
        let full = UserTask(title: "placeholder")
        context.insert(devTask)
        context.insert(full)
        devTask.complete(at: Date(timeIntervalSince1970: 9_000))

        devTask.promote(to: full)
        try context.save()
        #expect(devTask.promotedTask === full && full.promotedFrom === devTask)
        #expect(full.title == "Ship onboarding")
        #expect(full.isCompleted && full.completedAt == Date(timeIntervalSince1970: 9_000))
    }

    @Test func mirroringReportsWhetherAnythingChanged() {
        let devTask = DevTask(title: "A")
        let full = UserTask(title: "A")
        devTask.promote(to: full)
        #expect(devTask.mirrorOntoPromotedTask() == false)
        devTask.title = "B"
        #expect(devTask.mirrorOntoPromotedTask())
        #expect(full.title == "B")

        devTask.complete()
        #expect(devTask.mirrorOntoPromotedTask())
        #expect(full.isCompleted)
        #expect(devTask.mirrorOntoPromotedTask() == false)   // now in step
    }

    /// Helix kept a UUID and needed orphan clean-up; a relationship clears itself.
    @Test func purgingThePromotedTaskClearsTheLink() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let devTask = DevTask(title: "x")
        let full = UserTask(title: "x")
        context.insert(devTask)
        context.insert(full)
        devTask.promote(to: full)
        try context.save()

        context.delete(full)
        try context.save()
        #expect(devTask.promotedTask == nil)
        #expect(try context.fetchCount(FetchDescriptor<DevTask>()) == 1)
    }

    @Test func aTrashedPromotedTaskIsNotMirrored() {
        let devTask = DevTask(title: "x")
        let full = UserTask(title: "x")
        devTask.promote(to: full)
        full.moveToTrash()
        devTask.title = "changed"
        #expect(devTask.livePromotedTask == nil)
        #expect(devTask.mirrorOntoPromotedTask() == false)
        #expect(full.title == "x")
    }
}
