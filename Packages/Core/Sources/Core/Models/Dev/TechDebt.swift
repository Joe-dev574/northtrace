//
//  TechDebt.swift
//  Core
//
//  Ported from Helix 1's DebtSurfaceable.swift (Phase 2, file 29), plus the list rule from
//  TechDebtView. Changes from Helix:
//  - The age is worked out from a protocol *requirement* (`closedAt`), so it's the same through
//    `any DebtSurfaceable` as on the model. Helix's `age` lived only in a protocol extension;
//    calls through the protocol were dispatched statically to it and measured a resolved issue
//    to today, while IssueLog's own `age` stopped at its resolution, so one issue showed two
//    ages. `ageDescription` (English, copied in IssueLog) becomes `daysOpen(now:calendar:)`.
//  - The kind is an enum (`DebtKind`) with translatable labels, not the strings "Issue"/"Task".
//  - Which items the Tech Debt list shows (flagged, not in the Trash, open unless resolved ones
//    are wanted, matching the search, oldest first) is `TechDebt.items`, a tested rule; Helix
//    kept it in the view and searched fewer fields there than in the issue log.
//  - The header said IssueLog and UserTask conform; it's IssueLog and DevTask.
//

import Foundation

/// What kind of item a tech-debt row is.
public nonisolated enum DebtKind: String, CaseIterable, Identifiable, Sendable {
    case issue
    case task

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .issue: String(localized: "Issue", bundle: .module)
        case .task:  String(localized: "Task", bundle: .module)
        }
    }

    public var systemImage: String {
        switch self {
        case .issue: "exclamationmark.triangle"
        case .task:  "checklist"
        }
    }
}

/// Anything that can be flagged as tech debt: issues and plan tasks.
public nonisolated protocol DebtSurfaceable: SyncedRecord {
    var title: String { get }
    var isTechDebt: Bool { get }
    var debtKind: DebtKind { get }
    /// When the item was resolved or completed; `nil` while it's still open.
    var closedAt: Date? { get }
    func matches(query: String) -> Bool
}

nonisolated extension DebtSurfaceable {
    public var isDebtOpen: Bool { closedAt == nil }

    /// Whole calendar days from creation to closing, or to `now` while open. Screens word it
    /// ("Today", "3 days", "2 weeks") with plurals.
    public func daysOpen(now: Date = .now, calendar: Calendar = .current) -> Int {
        let end = closedAt ?? now
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: createdAt), to: calendar.startOfDay(for: end)
        ).day ?? 0
        return max(0, days)
    }
}

extension IssueLog: DebtSurfaceable {
    public var debtKind: DebtKind { .issue }
    public var closedAt: Date? { resolvedAt }
}

extension DevTask: DebtSurfaceable {
    public var debtKind: DebtKind { .task }
    public var closedAt: Date? { completedAt }

    /// Every word of `query` in the title or details (`TextSearch`).
    public func matches(query: String) -> Bool {
        TextSearch.matches(query, in: [title, details ?? ""])
    }
}

/// The Tech Debt list rule.
public nonisolated enum TechDebt {
    /// Flagged items not in the Trash, open ones only unless `includeClosed`, matching `query`
    /// (empty matches everything), oldest first so the oldest debt is on top.
    public static func items(
        issues: [IssueLog],
        tasks: [DevTask],
        includeClosed: Bool = false,
        query: String = ""
    ) -> [any DebtSurfaceable] {
        let all: [any DebtSurfaceable] = issues + tasks
        return all
            .filter { $0.isTechDebt && !$0.isInTrash }
            .filter { includeClosed || $0.isDebtOpen }
            .filter { $0.matches(query: query) }
            .sorted { $0.createdAt < $1.createdAt }
    }
}
