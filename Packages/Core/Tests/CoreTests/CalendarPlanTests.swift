import Foundation
import SwiftData
import Testing
@testable import Core

struct CalendarPlanTests {

    private let taskID = UUID()
    private let due = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private let lastMatch = Date(timeIntervalSinceReferenceDate: 790_000_000)

    private func task(sends: Bool = true, trashed: Bool = false, title: String = "Dentist", due: Date?? = nil,
                      eventID: String? = "E1", syncedAt: Date? = nil, updatedAt: Date? = nil) -> CalendarPlan.TaskState {
        CalendarPlan.TaskState(id: taskID, sendsToCalendar: sends, isInTrash: trashed, title: title,
                               dueDate: due ?? self.due, eventID: eventID, syncedAt: syncedAt ?? lastMatch,
                               updatedAt: updatedAt ?? lastMatch)
    }

    private func event(_ id: String = "E1", title: String = "Dentist", start: Date? = nil, created: Date? = nil,
                       modified: Date? = nil, linked: Bool = true) -> CalendarEventSnapshot {
        CalendarEventSnapshot(externalID: id, creationDate: created ?? lastMatch, lastModified: modified ?? lastMatch,
                              title: title, start: start ?? due,
                              url: linked ? NavigationTarget.task(taskID).url : URL(string: "https://example.com"))
    }

    @Test func aTaskAddedWithADueDateGetsAnEvent() {
        let actions = CalendarPlan.actions(tasks: [task(eventID: nil, syncedAt: .distantPast)], events: [], seen: [])
        #expect(actions == [.create(task: taskID)])
    }

    @Test func matchingTaskAndEventNeedNothing() {
        #expect(CalendarPlan.actions(tasks: [task()], events: [event()], seen: ["E1"]).isEmpty)
    }

    /// No due date, in the Trash, or switched off: the event goes.
    @Test func aTaskThatDoesntBelongLosesItsEvent() {
        for state in [task(due: .some(nil)), task(trashed: true), task(sends: false)] {
            #expect(CalendarPlan.actions(tasks: [state], events: [event()], seen: ["E1"])
                    == [.remove(event: "E1", task: taskID)])
        }
    }

    /// An event this Mac saw and that's now gone was deleted in Calendar; one it never saw may
    /// still be arriving from another Mac.
    @Test func aDeletedEventUnlinksOnlyOnceSeen() {
        #expect(CalendarPlan.actions(tasks: [task()], events: [], seen: ["E1"]) == [.unlink(task: taskID)])
        #expect(CalendarPlan.actions(tasks: [task()], events: [], seen: []).isEmpty)
    }

    @Test func duplicatesKeepTheOldestEverywhere() {
        let older = event("E2", created: Date(timeIntervalSinceReferenceDate: 1))
        let newer = event("E1", created: Date(timeIntervalSinceReferenceDate: 2))
        let actions = CalendarPlan.actions(tasks: [task(eventID: "E2")], events: [newer, older], seen: [])
        #expect(actions == [.remove(event: "E1", task: nil)])
    }

    @Test func aChangedTaskIsPushedAndAMovedEventIsPulled() {
        let later = lastMatch.addingTimeInterval(3_600)
        let renamed = task(title: "Dentist at 3", updatedAt: later)
        #expect(CalendarPlan.actions(tasks: [renamed], events: [event()], seen: [])
                == [.update(task: taskID, event: "E1", pull: false, push: true)])

        let moved = event(start: due.addingTimeInterval(86_400), modified: later)
        #expect(CalendarPlan.actions(tasks: [task()], events: [moved], seen: [])
                == [.update(task: taskID, event: "E1", pull: true, push: false)])
    }

    /// Both changed since the last match: the later change wins.
    @Test func whenBothChangedTheLaterWins() {
        let taskTime = lastMatch.addingTimeInterval(100), eventTime = lastMatch.addingTimeInterval(200)
        let moved = event(start: due.addingTimeInterval(86_400), modified: eventTime)
        let changedTask = task(due: .some(due.addingTimeInterval(3_600)), updatedAt: taskTime)
        #expect(CalendarPlan.actions(tasks: [changedTask], events: [moved], seen: [])
                == [.update(task: taskID, event: "E1", pull: true, push: false)])
    }

    /// Neither side changed since the last match, yet they differ: the newer copy is on its way.
    @Test func aDifferenceWithNoChangeWaits() {
        let moved = event(start: due.addingTimeInterval(86_400))
        #expect(CalendarPlan.actions(tasks: [task()], events: [moved], seen: []).isEmpty)
    }

    @Test func ordinaryEventsAndUnknownTasksAreLeftAlone() {
        let ordinary = event("E9", linked: false)
        let otherTask = CalendarEventSnapshot(externalID: "E8", creationDate: nil, lastModified: nil, title: "x",
                                              start: due, url: NavigationTarget.task(UUID()).url)
        #expect(CalendarPlan.actions(tasks: [], events: [ordinary, otherTask], seen: ["E8", "E9"]).isEmpty)
    }

    @Test func aFoundEventIsLinkedWhenTheTaskDoesntKnowIt() {
        #expect(CalendarPlan.actions(tasks: [task(eventID: nil, syncedAt: .distantPast)], events: [event()], seen: [])
                .first == .update(task: taskID, event: "E1", pull: false, push: false))
    }

    /// The link records aren't edits; an unlinked event turns the switch off but keeps the task.
    @Test @MainActor func theTaskSideKeepsItsEditDateForSyncRecords() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let task = UserTask(title: "Dentist", dueDate: due)
        container.mainContext.insert(task)
        task.setSendsToCalendar(true, at: lastMatch)
        let edited = task.updatedAt
        task.markSynced(withEvent: "E1", at: lastMatch.addingTimeInterval(60))
        #expect(task.updatedAt == edited && task.calendarEventID == "E1")
        task.unlinkCalendarEvent()
        #expect(!task.sendsToCalendar && task.calendarEventID == nil && !task.isInTrash)
    }
}
