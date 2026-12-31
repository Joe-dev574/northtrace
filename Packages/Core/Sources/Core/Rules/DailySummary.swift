//
//  DailySummary.swift
//  Core
//
//  What a new daily note starts with (Phase 7, file 87b), taken out of Helix 1's
//  Services/DailyNoteService.swift so it's tested: yesterday's wins across tasks and the Dev
//  module, and what's due today, as Markdown. Changes from Helix:
//  - Facts are worked out here from the items, with the date passed in; Helix's Today screen
//    worked them out and handed them over, each with its own copy of "yesterday".
//  - Today's tasks are the Today screen's own (`TodaySnapshot.dueByToday`: overdue, then due
//    today), plus flagged tasks with no date, as Helix did.
//  - No placeholder lines written in as text (decision 62563E70): no empty "- [ ] ", no
//    "- " under Blockers. The headings are the structure; an empty section is just a heading.
//    "Nothing was closed out yesterday" is a fact, so it stays.
//  - Headings and fallback titles come from the String Catalog; the focus banner is gone with
//    focus filters.
//  - Titles are kept on one line, so a captured post's line breaks can't split a list item
//    (Joseph, 2026-11-23), and today's tasks are linked to the note (`forTodayIDs`).
//

import Foundation

public nonisolated struct DailySummary: Equatable, Sendable {
    public var tasksDone: [String] = []
    public var plansShipped: [String] = []
    public var issuesResolved: [String] = []
    public var devTasksDone: [String] = []
    public var decisionsMade: [String] = []
    public var forToday: [String] = []
    /// The tasks behind `forToday`, linked to the note so its "tasks found" doesn't offer them
    /// again and its inspector lists them.
    public var forTodayIDs: [UUID] = []

    /// At most this many lines per list, as in Helix.
    public static let limit = 15

    public var hasWins: Bool {
        !(tasksDone.isEmpty && plansShipped.isEmpty && issuesResolved.isEmpty
          && devTasksDone.isEmpty && decisionsMade.isEmpty)
    }

    public init(tasksDone: [String] = [], plansShipped: [String] = [], issuesResolved: [String] = [],
                devTasksDone: [String] = [], decisionsMade: [String] = [], forToday: [String] = []) {
        self.tasksDone = tasksDone
        self.plansShipped = plansShipped
        self.issuesResolved = issuesResolved
        self.devTasksDone = devTasksDone
        self.decisionsMade = decisionsMade
        self.forToday = forToday
    }

    /// The summary for the day of `now`: what was closed out the calendar day before, and
    /// what's due by the end of today. Trashed items are left out.
    @MainActor
    public init(tasks: [UserTask], plans: [BuildPlan], issues: [IssueLog], devTasks: [DevTask],
                decisions: [Decision], now: Date = .now, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        func wasYesterday(_ date: Date?) -> Bool {
            guard let date else { return false }
            return date >= yesterday && date < today
        }
        func titles<Record: SyncedRecord>(_ records: [Record], _ title: (Record) -> String, fallback: String) -> [String] {
            records.prefix(Self.limit).map {
                let text = Self.oneLine(title($0))
                return text.isEmpty ? fallback : text
            }
        }
        let live = tasks.filter { !$0.isInTrash }
        tasksDone = titles(live.filter { $0.isCompleted && wasYesterday($0.completedAt) }, \.title,
                           fallback: String(localized: "Untitled task", bundle: .module))
        plansShipped = titles(plans.filter { !$0.isInTrash && wasYesterday($0.shippedAt) }, \.title,
                              fallback: String(localized: "Untitled plan", bundle: .module))
        issuesResolved = titles(issues.filter { !$0.isInTrash && wasYesterday($0.resolvedAt) }, \.title,
                                fallback: String(localized: "Untitled issue", bundle: .module))
        devTasksDone = titles(devTasks.filter { !$0.isInTrash && $0.isCompleted && wasYesterday($0.completedAt) }, \.title,
                              fallback: String(localized: "Untitled Dev task", bundle: .module))
        decisionsMade = titles(decisions.filter { !$0.isInTrash && wasYesterday($0.decidedAt) }, \.title,
                               fallback: String(localized: "Untitled decision", bundle: .module))
        let due = TodaySnapshot.dueByToday(live, now: now, calendar: calendar)
        let flagged = live.filter { $0.isFlagged && !$0.isCompleted && $0.dueDate == nil }
        forToday = titles(due + flagged, \.title, fallback: String(localized: "Untitled task", bundle: .module))
        forTodayIDs = (due + flagged).prefix(Self.limit).map(\.id)
    }

    /// A title on one line: a line break would end the Markdown list item early (captured
    /// posts often have several lines). Spaces, so the line still matches the task's title
    /// when the note looks for tasks found (`NoteTaskExtractor.key`).
    static func oneLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// The note's Markdown: Yesterday's Wins (by kind), Today's Focus, Blockers and Notes.
    public var markdown: String {
        var lines = ["## ✅ " + String(localized: "Yesterday's Wins", bundle: .module)]
        if hasWins {
            let groups: [(String, [String], String)] = [
                (String(localized: "Tasks", bundle: .module), tasksDone, "- [x] "),
                (String(localized: "Shipped Plans", bundle: .module), plansShipped, "- 🚢 "),
                (String(localized: "Resolved Issues", bundle: .module), issuesResolved, "- 🐛 "),
                (String(localized: "Completed Dev Tasks", bundle: .module), devTasksDone, "- [x] "),
                (String(localized: "Decisions Made", bundle: .module), decisionsMade, "- 🔖 "),
            ]
            for (heading, items, marker) in groups where !items.isEmpty {
                lines.append("**\(heading)**")
                lines += items.map { marker + $0 }
                lines.append("")
            }
        } else {
            lines.append(String(localized: "Nothing was closed out yesterday.", bundle: .module))
            lines.append("")
        }
        lines.append("## 🎯 " + String(localized: "Today's Focus", bundle: .module))
        if forToday.isEmpty {
            lines.append(String(localized: "Nothing is due today.", bundle: .module))
        } else {
            lines += forToday.map { "- [ ] " + $0 }
        }
        lines.append("")
        lines.append("## 🧱 " + String(localized: "Blockers", bundle: .module))
        lines.append("")
        lines.append("## 📝 " + String(localized: "Notes", bundle: .module))
        lines.append("")
        return lines.joined(separator: "\n")
    }
}
