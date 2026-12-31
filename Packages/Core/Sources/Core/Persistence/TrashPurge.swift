//
//  TrashPurge.swift
//  Core
//
//  Phase 2 (soft delete), reworked from Helix 1's Services/TrashManager.swift. Changes from
//  Helix:
//  - Items are removed for good after a fixed 7 days, as decided. Helix defaulted to 30 days
//    with a setting (7–90 days or Never), and with Never its countdown still said "Deletes in
//    30 days" because the getter turned 0 back into 30.
//  - One calendar-day rule (`TrashSchedule`) drives both the countdown and the purge. Helix
//    counted calendar days for the countdown but compared exact times for the purge, and ran
//    the purge only 24 hours after launch, so "Deletes today" could stay for another day.
//  - Every model is covered (they all use the Trash now), not just notes and tasks.
//  - Purged items aren't announced with a notification; screens check `isLive`. Empty Trash
//    clears the undo history, so Undo can't reach an item that no longer exists.
//  - Facts, not sentences: `daysLeft` instead of "Deletes in 15 days".
//

import Design
import Foundation
import OSLog
import SwiftData

/// When a trashed item is removed for good. Pure, so the countdown and the purge agree.
public nonisolated enum TrashSchedule {

    /// How long an item stays in the Trash, in calendar days.
    public static let retentionDays = 7

    /// The calendar day the item is removed on: the day it was trashed plus `retentionDays`.
    public static func purgeDay(deletedAt: Date, calendar: Calendar = .current) -> Date {
        let trashedDay = calendar.startOfDay(for: deletedAt)
        return calendar.date(byAdding: .day, value: retentionDays, to: trashedDay) ?? trashedDay
    }

    /// Whole days until removal; 0 means it goes today.
    public static func daysLeft(deletedAt: Date, now: Date = .now, calendar: Calendar = .current) -> Int {
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: now), to: purgeDay(deletedAt: deletedAt, calendar: calendar)
        ).day ?? 0
        return max(0, days)
    }

    /// `true` once the item's purge day has come.
    public static func isDue(deletedAt: Date, now: Date = .now, calendar: Calendar = .current) -> Bool {
        calendar.startOfDay(for: now) >= purgeDay(deletedAt: deletedAt, calendar: calendar)
    }
}

extension SyncedRecord {
    /// Whole days until this trashed item is removed for good; `nil` when it isn't in the Trash.
    public func daysUntilPurge(now: Date = .now, calendar: Calendar = .current) -> Int? {
        deletedAt.map { TrashSchedule.daysLeft(deletedAt: $0, now: now, calendar: calendar) }
    }
}

/// Removes trashed items for good: the daily purge of items past their 7 days, Empty Trash, and
/// Delete Now on one item.
@MainActor
public enum TrashPurge {

    /// Rows removed, by model name.
    public struct Report: Equatable, Sendable {
        public var removed: [String: Int] = [:]
        public var total: Int { removed.values.reduce(0, +) }
    }

    /// Removes every trashed item whose purge day has come. Run at launch (and daily while the
    /// app stays open). Every device decides from the same `deletedAt`, so they agree.
    @discardableResult
    public static func run(in context: ModelContext, now: Date = .now, calendar: Calendar = .current) -> Report {
        purge(in: context) { row in
            row.deletedAt.map { TrashSchedule.isDue(deletedAt: $0, now: now, calendar: calendar) } ?? false
        }
    }

    /// Removes everything in the Trash now, whatever its age (the Empty Trash command).
    @discardableResult
    public static func emptyTrash(in context: ModelContext) -> Report {
        purge(in: context) { _ in true }
    }

    /// Removes one trashed item now, with what went to the Trash with it (a project's or
    /// folder's contents). The Trash screen's Delete Now.
    @discardableResult
    public static func deleteNow(_ record: any SyncedRecord, in context: ModelContext) -> Report {
        guard record.isInTrash else { return Report() }
        let contents: [any SyncedRecord] = switch record {
        case let project as Project: project.trashedContents
        case let folder as Folder: folder.trashedContents
        case let plan as BuildPlan: plan.trashedContents
        default: []
        }
        let doomed = Set(([record] + contents).map { ObjectIdentifier($0) })
        return purge(in: context) { doomed.contains(ObjectIdentifier($0)) }
    }

    // MARK: - Removing

    /// Removes every trashed row `isGone` picks, model by model.
    private static func purge(in context: ModelContext, where isGone: (any SyncedRecord) -> Bool) -> Report {
        var report = Report()
        func pass<T: PersistentModel & SyncedRecord>(_ type: T.Type) {
            // `#Predicate` can't read a protocol's key path generically; the Trash is small, so
            // filtering in memory is fine.
            let rows = (try? context.fetch(FetchDescriptor<T>())) ?? []
            var count = 0
            for row in rows {
                // A release's parts may already be gone with their release (cascade).
                guard row.isLive, row.isInTrash, isGone(row) else { continue }
                context.delete(row)
                count += 1
            }
            if count > 0 { report.removed[String(describing: type), default: 0] += count }
        }

        // Containers first, so a release's (and a plan's) parts go with it; links from containers unlink.
        pass(Project.self)
        pass(Release.self)
        pass(BuildPlan.self)
        pass(PlanPhase.self)
        pass(Folder.self)
        pass(Constitution.self)
        pass(Capture.self)
        pass(Note.self)
        pass(UserTask.self)
        pass(Tag.self)
        pass(DevTask.self)
        pass(Decision.self)
        pass(IssueLog.self)
        pass(ReleaseChecklistItem.self)
        pass(ReviewSubmission.self)
        pass(NoteAttachment.self)

        if report.total > 0 {
            do {
                try context.save()
            } catch {
                AppLog.trash.error("The Trash couldn't be emptied: \(String(describing: error), privacy: .public)")
            }
            // Undo steps may point at items that no longer exist.
            context.undoManager?.removeAllActions()
            AppLog.trash.info("Removed \(report.total) trashed rows for good: \(String(describing: report.removed), privacy: .public)")
        }
        return report
    }
}
