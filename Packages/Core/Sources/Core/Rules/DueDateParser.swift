//
//  DueDateParser.swift
//  Core
//
//  Ported from Helix 1's NLPDateParser.swift (Phase 6, file 73): a due date from what the
//  person typed ("tomorrow 3pm", "next Friday", "May 15", "in 3 days"), found with Foundation's
//  `NSDataDetector`, in any language it reads. Changes from Helix:
//  - No ISO shortcut. Helix read "2026-12-01" with `ISO8601DateFormatter`, which means midnight
//    in UTC, so in the Americas the task fell due the evening before. The detector reads ISO
//    dates itself, on the right day.
//  - Whether the phrase named a time comes from the detector's answer, not from English words.
//    The detector gives a phrase without a time 12:00 exactly; Helix looked for "am", "pm",
//    "noon" and the like, so "morgen um 15 Uhr" lost its 15:00 to the 17:00 default. (English
//    "noon" and "midday" are still read as a time.)
//  - Returns facts (the date, the phrase's range, whether it named a time); the screen words
//    the preview. Helix built an English "in 2 days — Tue, Dec 1, 5 PM" string here.
//

import Foundation

public nonisolated enum DueDateParser {

    /// The time a date given without one gets: the end of the working day.
    public static let defaultHour = 17

    public struct Match: Equatable, Sendable {
        /// The due date: the phrase's date and time, or `defaultHour` when it named no time.
        public let date: Date
        /// Where the phrase is in the text, so a title can be written without it ("Buy milk
        /// tomorrow" → "Buy milk").
        public let range: Range<String.Index>
        /// Whether the phrase named a time ("3pm", "15:00", "noon").
        public let namesTime: Bool
    }

    /// The first date phrase in `text`, or `nil` when there's none.
    public static func firstMatch(in text: String, calendar: Calendar = .current) -> Match? {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue),
              let found = detector.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let detected = found.date,
              let range = Range(found.range, in: text)
        else { return nil }
        let time = calendar.dateComponents([.hour, .minute, .second], from: detected)
        let atNoon = time.hour == 12 && time.minute == 0 && time.second == 0
        let namesTime = !atNoon || namesNoon(String(text[range]))
        let date = namesTime ? detected
            : calendar.date(bySettingHour: defaultHour, minute: 0, second: 0, of: detected) ?? detected
        return Match(date: date, range: range, namesTime: namesTime)
    }

    /// The due date in `text`, or `nil` when it holds none.
    public static func parse(_ text: String, calendar: Calendar = .current) -> Date? {
        firstMatch(in: text, calendar: calendar)?.date
    }

    /// `text` with the date phrase taken out and the spacing tidied ("Buy milk tomorrow" →
    /// "Buy milk"), for a title typed together with its due date.
    public static func removing(_ match: Match, from text: String) -> String {
        var result = text
        result.removeSubrange(match.range)
        return result.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// "noon" and "midday" ask for 12:00 itself, which is also what a phrase with no time gets.
    private static func namesNoon(_ phrase: String) -> Bool {
        phrase.range(of: #"\b(noon|midday|12(:00)?\s*p\.?m\.?)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
    }
}
