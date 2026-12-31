import Foundation
import SwiftData
import Testing
@testable import Core

struct CalendarGridTests {

    /// A fixed Gregorian calendar, so the tests don't depend on the Mac's settings.
    private func calendar(firstWeekday: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar(firstWeekday: 1).date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    @Test func aWeekStartsOnThePersonsFirstWeekday() {
        // Wednesday 2 December 2026.
        let sunday = CalendarGrid.week(containing: date(2026, 12, 2), calendar: calendar(firstWeekday: 1))
        let monday = CalendarGrid.week(containing: date(2026, 12, 2), calendar: calendar(firstWeekday: 2))
        #expect(sunday.first == date(2026, 11, 29) && sunday.count == 7)
        #expect(monday.first == date(2026, 11, 30))
    }

    @Test func theMonthGridIsWholeWeeksStartingUnderTheRightWeekday() {
        // December 2026 starts on a Tuesday.
        let grid = CalendarGrid.month(containing: date(2026, 12, 15), calendar: calendar(firstWeekday: 1))
        #expect(grid.count % 7 == 0)
        #expect(grid.prefix(2).allSatisfy { $0 == nil })
        #expect(grid[2] == date(2026, 12, 1))
        #expect(grid.compactMap { $0 }.count == 31)
    }

    @Test func dragsSnapToTheQuarterHour() {
        #expect(CalendarGrid.snappedMinutes(forDrag: 20, hourHeight: 72) == 15)   // 16.7 minutes
        #expect(CalendarGrid.snappedMinutes(forDrag: -40, hourHeight: 72) == -30) // -33.3 minutes
        #expect(CalendarGrid.snappedMinutes(forDrag: 5, hourHeight: 72) == 0)
    }

    @Test @MainActor func tasksDueOnADayLeaveOutDoneAndTrashed() throws {
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let open = UserTask(title: "Open", dueDate: date(2026, 12, 2, 9))
        let early = UserTask(title: "Early", dueDate: date(2026, 12, 2, 7))
        let done = UserTask(title: "Done", dueDate: date(2026, 12, 2, 10))
        let trashed = UserTask(title: "Trashed", dueDate: date(2026, 12, 2, 11))
        let otherDay = UserTask(title: "Other", dueDate: date(2026, 12, 3, 9))
        [open, early, done, trashed, otherDay].forEach(context.insert)
        done.complete()
        trashed.moveToTrash()
        let due = CalendarGrid.tasksDue(on: date(2026, 12, 2, 12), in: [open, early, done, trashed, otherDay],
                                        calendar: calendar(firstWeekday: 1))
        #expect(due.map(\.title) == ["Early", "Open"])
    }

    @Test func overlappingEventsSitSideBySide() {
        let nine = date(2026, 12, 2, 9), ten = date(2026, 12, 2, 10), eleven = date(2026, 12, 2, 11)
        let half = date(2026, 12, 2, 9, 30), noon = date(2026, 12, 2, 12), one = date(2026, 12, 2, 13)
        // 9–11 and 9:30–10 overlap; 10–11 reuses the free second column; 12–1 stands alone.
        let placements = EventColumns.place([nine..<eleven, half..<ten, ten..<eleven, noon..<one])
        #expect(placements[0] == .init(column: 0, columns: 2))
        #expect(placements[1] == .init(column: 1, columns: 2))
        #expect(placements[2] == .init(column: 1, columns: 2))
        #expect(placements[3] == .init(column: 0, columns: 1))
    }

    @Test func aNewEventStartsAtTheNextHourTodayAndAtNineOtherwise() {
        let utc = calendar(firstWeekday: 1)
        let now = date(2026, 12, 2, 14, 20)
        #expect(CalendarGrid.defaultStart(on: now, now: now, calendar: utc) == date(2026, 12, 2, 15))
        #expect(CalendarGrid.defaultStart(on: date(2026, 12, 5), now: now, calendar: utc) == date(2026, 12, 5, 9))
        // Late in the evening the next hour is tomorrow, so today's event starts at 9 like any other day.
        let late = date(2026, 12, 2, 23, 30)
        #expect(CalendarGrid.defaultStart(on: late, now: late, calendar: utc) == date(2026, 12, 2, 9))
    }
}

