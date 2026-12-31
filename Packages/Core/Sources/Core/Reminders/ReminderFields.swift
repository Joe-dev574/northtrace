//
//  ReminderFields.swift
//  Core
//
//  The mapping half of Helix 1's RemindersSync.swift (Phase 6, file 77): how a task's fields
//  read in Apple Reminders and back, without EventKit, so it's tested. The service that talks
//  to EventKit is the Mac app's (`RemindersSync`). Changes from Helix:
//  - Priorities map by Reminders' three levels. Helix wrote High as 5, which Reminders shows
//    as Medium, and read it back as High, so a task's priority changed on its first round trip.
//    Now a level that hasn't changed leaves the task's priority alone, so Urgent survives.
//  - A due date without a time (typed in Reminders) is due at the end of the working day, as
//    in the rest of NorthTrace, and stays without a time in Reminders until the due date itself
//    changes. Helix read a date-only reminder as midnight.
//  - The task's link is `northtrace://task/<id>`, on its own line after the details; Helix's
//    `helix://` links belong to Helix's own lists, which NorthTrace never reads.
//  - A reminder imported on two Macs gets the same task id (`importedTaskID`), so the two copies
//    merge (`DuplicateRepair`) instead of becoming two tasks.
//

import Foundation

/// What a task and its reminder share. Two values are equal when there's nothing to sync.
public nonisolated struct ReminderFields: Equatable, Sendable {
    public var title: String
    /// The details, trimmed; `nil` when there are none.
    public var details: String?
    /// To the minute: Reminders doesn't keep seconds.
    public var dueDate: Date?
    public var isCompleted: Bool
    public var priority: ReminderPriority

    public init(title: String, details: String?, dueDate: Date?, isCompleted: Bool, priority: ReminderPriority) {
        self.title = title
        let trimmed = details?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.details = trimmed?.isEmpty == false ? trimmed : nil
        self.dueDate = dueDate.map { Date(timeIntervalSinceReferenceDate: ($0.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60) }
        self.isCompleted = isCompleted
        self.priority = priority
    }
}

/// Reminders' priority levels. EventKit stores 1–4 as High, 5 as Medium, 6–9 as Low and 0 as
/// none; NorthTrace reads none as Low, its own lowest priority.
public nonisolated enum ReminderPriority: Equatable, Sendable {
    case high, medium, low

    public init(eventKitValue: Int) {
        switch eventKitValue {
        case 1...4: self = .high
        case 5: self = .medium
        default: self = .low
        }
    }

    /// The number written to a reminder: the values the Reminders app itself uses, and none for
    /// Low, so a new task doesn't show a "!" in Reminders.
    public var eventKitValue: Int {
        switch self {
        case .high: 1
        case .medium: 5
        case .low: 0
        }
    }
}

nonisolated extension TaskPriority {

    /// The level a task's priority shows as in Reminders; Urgent and High both show as High.
    public var reminderLevel: ReminderPriority {
        switch self {
        case .urgent, .high: .high
        case .medium: .medium
        case .low: .low
        }
    }

    /// This priority after its reminder was set to `level`: unchanged while the level is the
    /// same (so Urgent stays Urgent), otherwise the level's own priority.
    public func adopting(_ level: ReminderPriority) -> TaskPriority {
        guard level != reminderLevel else { return self }
        switch level {
        case .high: return .high
        case .medium: return .medium
        case .low: return .low
        }
    }
}

/// Due dates between a task (always with a time) and a reminder (with or without one).
public nonisolated enum ReminderDue {

    /// A reminder's due date: its time, or `DueDateParser.defaultHour` when it has none.
    public static func date(from components: DateComponents?, calendar: Calendar = .current) -> Date? {
        guard var components, components.year != nil, components.month != nil, components.day != nil else { return nil }
        if components.hour == nil {
            components.hour = DueDateParser.defaultHour
            components.minute = 0
        }
        return calendar.date(from: components)
    }

    /// What to write as a reminder's due date. A reminder without a time keeps it that way
    /// while the task is still due when that reminder says.
    public static func components(for date: Date?, current: DateComponents?,
                                  calendar: Calendar = .current) -> DateComponents? {
        guard let date else { return nil }
        if let current, current.hour == nil, Self.date(from: current, calendar: calendar) == date {
            return current
        }
        return calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
    }
}

/// A reminder's notes: the task's details, then the task's link on its own line.
public nonisolated enum ReminderNotes {

    private static let linkPrefix = "\(NavigationTarget.linkScheme)://\(NavigationTarget.Kind.task.rawValue)/"

    /// The notes written to the reminder of the task `taskID`.
    public static func text(details: String?, taskID: UUID) -> String {
        let link = NavigationTarget.task(taskID).url?.absoluteString ?? linkPrefix + taskID.uuidString
        guard let details = details?.trimmingCharacters(in: .whitespacesAndNewlines), !details.isEmpty else {
            return link
        }
        return "\(details)\n\n\(link)"
    }

    /// The details in a reminder's notes: everything but NorthTrace's link lines.
    public static func details(from notes: String?) -> String? {
        guard let notes else { return nil }
        let kept = notes.components(separatedBy: .newlines)
            .filter { !isLinkLine($0) }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return kept.isEmpty ? nil : kept
    }

    /// The task a reminder's notes link to, if any.
    public static func taskID(in notes: String?) -> UUID? {
        guard let notes else { return nil }
        for line in notes.components(separatedBy: .newlines) where isLinkLine(line) {
            if let url = URL(string: line.trimmingCharacters(in: .whitespaces)),
               case .task(let id)? = NavigationTarget(url: url) {
                return id
            }
        }
        return nil
    }

    private static func isLinkLine(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix(linkPrefix)
    }
}

/// What NorthTrace knows about one reminder in its list, read from EventKit.
public nonisolated struct ReminderSnapshot: Equatable, Sendable {
    /// `calendarItemExternalIdentifier`: the same on every device.
    public let externalID: String
    public let creationDate: Date?
    public let lastModified: Date?
    /// The reminder's link field (Share ▸ Reminders puts web pages there).
    public let url: URL?
    public let fields: ReminderFields
    /// The task its notes link to.
    public let linkedTaskID: UUID?

    public init(externalID: String, creationDate: Date?, lastModified: Date?, title: String?, notes: String?,
                url: URL?, due: DateComponents?, isCompleted: Bool, priority: Int, calendar: Calendar = .current) {
        self.externalID = externalID
        self.creationDate = creationDate
        self.lastModified = lastModified
        self.url = url
        self.fields = ReminderFields(title: title ?? "", details: ReminderNotes.details(from: notes),
                                     dueDate: ReminderDue.date(from: due, calendar: calendar),
                                     isCompleted: isCompleted, priority: ReminderPriority(eventKitValue: priority))
        self.linkedTaskID = ReminderNotes.taskID(in: notes)
    }

    /// The id of the task made from this reminder: derived from its external identifier, so two
    /// Macs importing the same reminder make the same task, which `DuplicateRepair` merges.
    public var importedTaskID: UUID {
        UUID.derived(from: "reminder:\(externalID)")
    }
}
