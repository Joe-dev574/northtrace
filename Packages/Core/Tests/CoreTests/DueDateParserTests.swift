import Foundation
import Testing
@testable import Core

/// NSDataDetector reads phrases against today, so the expected dates are built from today too.
struct DueDateParserTests {

    private let calendar = Calendar.current

    private func day(offset: Int) throws -> Date {
        try #require(calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: .now)))
    }

    private func at(_ hour: Int, _ minute: Int = 0, on day: Date) throws -> Date {
        try #require(calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day))
    }

    @Test func aDayWithoutATimeIsDueAtTheEndOfTheWorkingDay() throws {
        let match = try #require(DueDateParser.firstMatch(in: "tomorrow"))
        #expect(match.date == (try at(17, on: try day(offset: 1))))
        #expect(!match.namesTime)
    }

    @Test func aNamedTimeIsKept() throws {
        #expect(DueDateParser.parse("tomorrow 3pm") == (try at(15, on: try day(offset: 1))))
        #expect(DueDateParser.parse("noon tomorrow") == (try at(12, on: try day(offset: 1))))
    }

    /// Helix checked for English time words, so a German time was replaced with 17:00.
    @Test func aTimeInAnotherLanguageIsKept() throws {
        let match = try #require(DueDateParser.firstMatch(in: "morgen um 15 Uhr"))
        #expect(match.namesTime)
        #expect(match.date == (try at(15, on: try day(offset: 1))))
    }

    /// Helix's ISO shortcut read midnight UTC, the evening before in the Americas.
    @Test func anISODateFallsOnThatDay() throws {
        let date = try #require(DueDateParser.parse("2026-12-01"))
        let parts = calendar.dateComponents([.year, .month, .day, .hour], from: date)
        #expect(parts.year == 2026 && parts.month == 12 && parts.day == 1)
        #expect(parts.hour == 17)
    }

    @Test func thePhraseCanBeTakenOutOfATitle() throws {
        let title = "Buy milk tomorrow at 9:30 please"
        let match = try #require(DueDateParser.firstMatch(in: title))
        #expect(String(title[match.range]) == "tomorrow at 9:30")
        #expect(DueDateParser.removing(match, from: title) == "Buy milk please")
    }

    @Test func textWithoutADateHasNone() {
        #expect(DueDateParser.parse("") == nil)
        #expect(DueDateParser.parse("   ") == nil)
        #expect(DueDateParser.parse("Call the plumber") == nil)
    }
}
