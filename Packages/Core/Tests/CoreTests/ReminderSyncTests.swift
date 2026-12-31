import Foundation
import SwiftData
import Testing
@testable import Core

struct ReminderFieldsTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago") ?? .current
        return calendar
    }

    /// Helix wrote High as 5 (Reminders' Medium) and read it back as High.
    @Test func prioritiesMapByReminderLevels() {
        #expect(ReminderPriority(eventKitValue: 1) == .high)
        #expect(ReminderPriority(eventKitValue: 4) == .high)
        #expect(ReminderPriority(eventKitValue: 5) == .medium)
        #expect(ReminderPriority(eventKitValue: 9) == .low)
        #expect(ReminderPriority(eventKitValue: 0) == .low)
        for priority in TaskPriority.allCases {
            let written = priority.reminderLevel.eventKitValue
            #expect(priority.adopting(ReminderPriority(eventKitValue: written)) == priority)
        }
        #expect(TaskPriority.urgent.adopting(.high) == .urgent)
        #expect(TaskPriority.urgent.adopting(.medium) == .medium)
        #expect(TaskPriority.low.adopting(.high) == .high)
    }

    @Test func aDateWithoutATimeIsDueAtTheEndOfTheWorkingDay() throws {
        let dateOnly = DateComponents(year: 2026, month: 11, day: 24)
        let due = try #require(ReminderDue.date(from: dateOnly, calendar: calendar))
        #expect(calendar.component(.hour, from: due) == DueDateParser.defaultHour)
        // Unchanged, it stays without a time in Reminders…
        #expect(ReminderDue.components(for: due, current: dateOnly, calendar: calendar) == dateOnly)
        // …and gets one once the task's due date moves.
        let later = due.addingTimeInterval(3600)
        #expect(ReminderDue.components(for: later, current: dateOnly, calendar: calendar)?.hour == 18)
        #expect(ReminderDue.components(for: nil, current: dateOnly, calendar: calendar) == nil)
        #expect(ReminderDue.date(from: DateComponents(hour: 9), calendar: calendar) == nil)
    }

    @Test func notesKeepTheDetailsAndTheLink() {
        let id = UUID()
        let notes = ReminderNotes.text(details: "  Bring the plans\nand the keys ", taskID: id)
        #expect(ReminderNotes.taskID(in: notes) == id)
        #expect(ReminderNotes.details(from: notes) == "Bring the plans\nand the keys")
        #expect(ReminderNotes.text(details: nil, taskID: id) == "northtrace://task/\(id.uuidString)")
        #expect(ReminderNotes.details(from: ReminderNotes.text(details: "", taskID: id)) == nil)
        #expect(ReminderNotes.taskID(in: "helix://task/\(id.uuidString)") == nil)
        #expect(ReminderNotes.taskID(in: "Northtrace://TASK/\(id.uuidString.lowercased())") == id)
    }

    @Test func fieldsCompareToTheMinuteAndIgnoreSurroundingSpace() {
        let date = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let a = ReminderFields(title: "Call", details: " Hi ", dueDate: date, isCompleted: false, priority: .low)
        let b = ReminderFields(title: "Call", details: "Hi", dueDate: date.addingTimeInterval(20), isCompleted: false, priority: .low)
        #expect(a == b)
        #expect(ReminderFields(title: "", details: "  ", dueDate: nil, isCompleted: false, priority: .low).details == nil)
    }

    /// Two Macs importing one reminder make the same task, so the copies merge.
    @Test func anImportedTaskIdComesFromTheReminder() {
        let one = snapshot("x-1").importedTaskID
        #expect(one == snapshot("x-1").importedTaskID)
        #expect(one != snapshot("x-2").importedTaskID)
        #expect(one.uuidString.dropFirst(14).first == "5")
    }
}

func snapshot(_ id: String, title: String = "Call", notes: String? = nil, created: Date? = nil,
              modified: Date? = nil, completed: Bool = false, url: URL? = nil) -> ReminderSnapshot {
    ReminderSnapshot(externalID: id, creationDate: created, lastModified: modified, title: title, notes: notes,
                     url: url, due: nil, isCompleted: completed, priority: 0)
}

struct ReminderPlanTests {

    private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func task(_ id: UUID = UUID(), sends: Bool = true, trashed: Bool = false, reminder: String? = nil,
                      synced: Date? = nil, updated: Date? = nil, title: String = "Call") -> ReminderPlan.TaskState {
        ReminderPlan.TaskState(id: id, sendsToReminders: sends, isInTrash: trashed, reminderID: reminder,
                               syncedAt: synced, updatedAt: updated ?? t0,
                               fields: ReminderFields(title: title, details: nil, dueDate: nil, isCompleted: false, priority: .low))
    }

    private func linked(_ id: String, to task: UUID, title: String = "Call", created: Date? = nil,
                        modified: Date? = nil) -> ReminderSnapshot {
        snapshot(id, title: title, notes: ReminderNotes.text(details: nil, taskID: task), created: created, modified: modified)
    }

    @Test func aSentTaskWithoutAReminderGetsOne() {
        let sent = task()
        #expect(ReminderPlan.actions(tasks: [sent, task(sends: false)], reminders: [], seen: []) == [.create(task: sent.id)])
    }

    /// Another Mac made the reminder; it hasn't arrived here, so it isn't made twice or unlinked.
    @Test func aReminderNotYetHereIsWaitedFor() {
        let sent = task(reminder: "r1", synced: t0)
        #expect(ReminderPlan.actions(tasks: [sent], reminders: [], seen: []).isEmpty)
    }

    /// The decision for this file: the task stays and stops being sent (Helix trashed it).
    @Test func aReminderDeletedInRemindersUnlinksItsTask() {
        let sent = task(reminder: "r1", synced: t0)
        #expect(ReminderPlan.actions(tasks: [sent], reminders: [], seen: ["r1"]) == [.unlink(task: sent.id)])
    }

    @Test func aTaskNoLongerSentOrTrashedLosesItsReminder() {
        let off = task(sends: false, reminder: "r1"), trashed = task(trashed: true, reminder: "r2")
        let actions = ReminderPlan.actions(tasks: [off, trashed],
                                           reminders: [linked("r1", to: off.id), linked("r2", to: trashed.id)], seen: [])
        #expect(actions == [.remove(reminder: "r1", task: off.id), .remove(reminder: "r2", task: trashed.id)])
        // Already gone: only the link is cleared, and the task stays sent for when it's restored.
        #expect(ReminderPlan.actions(tasks: [trashed], reminders: [], seen: ["r2"]) == [.forget(task: trashed.id)])
    }

    @Test func matchingFieldsNeedNothing() {
        let sent = task(reminder: "r1", synced: t0)
        #expect(ReminderPlan.actions(tasks: [sent], reminders: [linked("r1", to: sent.id, modified: t0)], seen: ["r1"]).isEmpty)
    }

    @Test func theSideThatChangedWins() {
        let later = t0.addingTimeInterval(60)
        let edited = task(reminder: "r1", synced: t0, updated: later, title: "Call Sam")
        #expect(ReminderPlan.actions(tasks: [edited], reminders: [linked("r1", to: edited.id, modified: t0)], seen: [])
                == [.update(task: edited.id, reminder: "r1", pull: false, push: true)])

        let unchanged = task(reminder: "r1", synced: t0)
        #expect(ReminderPlan.actions(tasks: [unchanged], reminders: [linked("r1", to: unchanged.id, title: "Call Sam", modified: later)], seen: [])
                == [.update(task: unchanged.id, reminder: "r1", pull: true, push: false)])
    }

    @Test func whenBothChangedTheLaterChangeWins() {
        let taskEdit = t0.addingTimeInterval(60), reminderEdit = t0.addingTimeInterval(120)
        let both = task(reminder: "r1", synced: t0, updated: taskEdit, title: "Call Sam")
        let reminder = linked("r1", to: both.id, title: "Call Jo", modified: reminderEdit)
        #expect(ReminderPlan.actions(tasks: [both], reminders: [reminder], seen: [])
                == [.update(task: both.id, reminder: "r1", pull: true, push: false)])
    }

    /// Neither side changed since the last match: a newer copy is on its way from another Mac.
    @Test func aDifferenceNeitherSideMadeWaits() {
        let sent = task(reminder: "r1", synced: t0, title: "Call Sam")
        #expect(ReminderPlan.actions(tasks: [sent], reminders: [linked("r1", to: sent.id, modified: t0)], seen: []).isEmpty)
    }

    @Test func aReminderFoundByItsIdentifierGetsItsLinkBack() {
        let sent = task(reminder: "r1", synced: t0)
        #expect(ReminderPlan.actions(tasks: [sent], reminders: [snapshot("r1", modified: t0)], seen: [])
                == [.update(task: sent.id, reminder: "r1", pull: false, push: true)])
    }

    @Test func aLinkedReminderFoundAfterALostIdentifierIsLinkedAgain() {
        let sent = task()
        #expect(ReminderPlan.actions(tasks: [sent], reminders: [linked("r9", to: sent.id)], seen: [])
                == [.update(task: sent.id, reminder: "r9", pull: false, push: false)])
    }

    /// Two Macs both made a reminder: every Mac keeps the oldest and removes the other.
    @Test func duplicateRemindersAreCutToOne() {
        let sent = task(reminder: "r2", synced: t0)
        let newer = linked("r2", to: sent.id, created: t0.addingTimeInterval(5), modified: t0)
        let older = linked("r1", to: sent.id, created: t0, modified: t0)
        #expect(ReminderPlan.actions(tasks: [sent], reminders: [newer, older], seen: [])
                == [.remove(reminder: "r2", task: nil), .update(task: sent.id, reminder: "r1", pull: false, push: false)])
    }

    @Test func remindersAddedInRemindersBecomeTasks() {
        let actions = ReminderPlan.actions(tasks: [], reminders: [snapshot("new"), snapshot("done", completed: true)], seen: [])
        #expect(actions == [.importReminder("new")])
    }

    /// Linked to a task this Mac doesn't have yet: neither imported again nor touched.
    @Test func aReminderForATaskNotHereIsLeftAlone() {
        #expect(ReminderPlan.actions(tasks: [], reminders: [linked("r1", to: UUID())], seen: ["r1"]).isEmpty)
    }
}

@MainActor
struct UserTaskReminderTests {

    @Test func theToggleTouchesTheTaskOnce() {
        let task = UserTask(title: "Call")
        task.updatedAt = .distantPast
        #expect(task.setSendsToReminders(true))
        #expect(task.updatedAt > .distantPast)
        #expect(!task.setSendsToReminders(true))
    }

    @Test func aReminderChangeGoesThroughTheTask() {
        let task = UserTask(title: "Call", priority: .urgent)
        let at = Date(timeIntervalSinceReferenceDate: 800_000_000)
        task.adoptReminder(ReminderFields(title: "Call Sam", details: "About Friday", dueDate: nil,
                                          isCompleted: true, priority: .high), at: at)
        #expect(task.title == "Call Sam")
        #expect(task.details == "About Friday")
        #expect(task.isCompleted && task.completedAt == at)
        #expect(task.priority == .urgent)                       // still High in Reminders
        #expect(task.updatedAt == at)
    }

    @Test func markingSyncedIsNotAnEdit() {
        let task = UserTask(title: "Call")
        task.updatedAt = .distantPast
        task.markSynced(withReminder: "r1")
        #expect(task.reminderID == "r1" && task.reminderSyncedAt != nil)
        #expect(task.updatedAt == .distantPast)
        task.setSendsToReminders(true)
        task.unlinkReminder()
        #expect(task.reminderID == nil && task.reminderSyncedAt == nil && !task.sendsToReminders)
    }

    @Test func aTaskMadeFromAReminderIsLinkedAndKeepsItsLink() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let reminder = snapshot("x-1", title: "Read this", notes: "Later", url: URL(string: "https://example.com/a"))
        let task = UserTask.makeFromReminder(reminder, context: context)
        #expect(task.id == reminder.importedTaskID)
        #expect(task.sendsToReminders && task.reminderID == "x-1")
        #expect(task.details == "Later\n\nhttps://example.com/a")
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<UserTask>()) == 1)
    }
}
