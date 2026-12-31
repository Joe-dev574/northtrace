//
//  DevAttention.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 33): the rules behind Dev Home, the plan pipeline (count
//  per stage) and the ranked "Needs attention" list. Changes from Helix:
//  - "Ready to ship" follows the plan's own next step (`nextAction` is Ship it…, so only a
//    Hardening plan with nothing open). Helix flagged any in-progress plan with nothing open,
//    so Dev Home said "choose Ship it…" for a Building plan whose next step was Move to
//    Hardening (decision C68F0C05).
//  - Overdue counts calendar days, like `BuildPlan.shipTarget`: a target of today isn't
//    overdue until tomorrow. Helix compared instants, so a plan due today became "past its
//    target date" at whatever time of day its date was set.
//  - Items carry facts (`Detail`) instead of English titles and subtitles ("… was rejected",
//    "Rejected under 2.1 — fix and resubmit", "open 3 days"); screens word them.
//  - Trashed plans, issues and releases are left out.
//

import Foundation

/// The Dev Home strip: how many plans are at each stage.
public nonisolated enum DevPipeline {

    public struct StageCount: Equatable, Sendable {
        public let stage: BuildStatus
        public let count: Int
    }

    /// The strip's stages, in flow order. Shipped counts the last `shippedWindowDays` days.
    public static let stages: [BuildStatus] = [.idea, .shaping, .building, .hardening, .shipped]
    public static let shippedWindowDays = 30

    public static func counts(plans: [BuildPlan], now: Date = .now, calendar: Calendar = .current) -> [StageCount] {
        let live = plans.filter { !$0.isInTrash }
        let today = calendar.startOfDay(for: now)
        return stages.map { stage in
            let count = live.filter { plan in
                guard plan.status == stage else { return false }
                guard stage == .shipped else { return true }
                guard let shippedAt = plan.shippedAt else { return false }
                let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: shippedAt), to: today).day ?? 0
                return days <= shippedWindowDays
            }.count
            return StageCount(stage: stage, count: count)
        }
    }
}

/// One row of Dev Home's "Needs attention" list.
public nonisolated struct DevAttentionItem: Identifiable {

    /// Most urgent first.
    public enum Reason: Int, Comparable, CaseIterable, Sendable {
        case rejected, criticalIssue, highIssue, overdue, readyToShip

        public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

        public var systemImage: String {
            switch self {
            case .rejected:      "xmark.octagon.fill"
            case .criticalIssue: "flame.fill"
            case .highIssue:     "arrow.up.circle.fill"
            case .overdue:       "calendar.badge.exclamationmark"
            case .readyToShip:   "shippingbox.fill"
            }
        }
    }

    /// What the row opens.
    public enum Target {
        case plan(BuildPlan)
        case issue(IssueLog)
        case release(Release)
    }

    /// The facts behind the row, for the screen to word.
    public enum Detail: Equatable, Sendable {
        /// The latest App Review submission was rejected, citing these guidelines (maybe none).
        case rejected(guidelines: [String])
        /// An open Critical or High issue, open this many calendar days.
        case openIssue(IssueSeverity, daysOpen: Int)
        /// Past its target date by this many days; `stage` is set for plans.
        case overdue(days: Int, target: Date, stage: BuildStatus?)
        /// A Hardening plan with nothing left open.
        case readyToShip
    }

    public let id: String
    public let reason: Reason
    /// The item's own name: the plan or issue title, or the release's project and version.
    /// Empty when it has none; screens show "Untitled".
    public let name: String
    public let detail: Detail
    public let target: Target
    /// Tie-breaker within a reason: older first.
    public let date: Date

    public static let limit = 6

    public static func items(
        plans: [BuildPlan],
        issues: [IssueLog],
        releases: [Release],
        now: Date = .now,
        calendar: Calendar = .current,
        limit: Int = DevAttentionItem.limit
    ) -> [DevAttentionItem] {
        var items: [DevAttentionItem] = []
        let today = calendar.startOfDay(for: now)

        func daysLate(_ target: Date) -> Int {
            calendar.dateComponents([.day], from: calendar.startOfDay(for: target), to: today).day ?? 0
        }

        for release in releases where release.releasedAt == nil && !release.isInTrash {
            let name = [release.project?.title, release.version]
                .compactMap { $0?.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            if let latest = release.latestSubmission, latest.outcome.isRejection {
                items.append(DevAttentionItem(
                    id: "rejected-\(release.id)", reason: .rejected, name: name,
                    detail: .rejected(guidelines: latest.guidelineList),
                    target: .release(release), date: latest.decidedAt ?? latest.submittedAt
                ))
            } else if let target = release.targetDate, daysLate(target) > 0 {
                items.append(DevAttentionItem(
                    id: "overdue-release-\(release.id)", reason: .overdue, name: name,
                    detail: .overdue(days: daysLate(target), target: target, stage: nil),
                    target: .release(release), date: target
                ))
            }
        }

        for issue in issues where issue.status.isOpen && !issue.isInTrash {
            let reason: Reason
            switch issue.severity {
            case .critical: reason = .criticalIssue
            case .high:     reason = .highIssue
            default:        continue
            }
            items.append(DevAttentionItem(
                id: "issue-\(issue.id)", reason: reason, name: issue.title,
                detail: .openIssue(issue.severity, daysOpen: issue.daysOpen(now: now, calendar: calendar)),
                target: .issue(issue), date: issue.createdAt
            ))
        }

        for plan in plans where !plan.isInTrash {
            if case .overdue(let days)? = plan.shipTarget(now: now, calendar: calendar), let target = plan.targetShipDate {
                items.append(DevAttentionItem(
                    id: "overdue-plan-\(plan.id)", reason: .overdue, name: plan.title,
                    detail: .overdue(days: days, target: target, stage: plan.status),
                    target: .plan(plan), date: target
                ))
            } else if plan.nextAction?.kind == .shipIt {
                items.append(DevAttentionItem(
                    id: "ready-\(plan.id)", reason: .readyToShip, name: plan.title,
                    detail: .readyToShip, target: .plan(plan), date: plan.updatedAt
                ))
            }
        }

        return Array(
            items.sorted { lhs, rhs in
                lhs.reason != rhs.reason ? lhs.reason < rhs.reason : lhs.date < rhs.date
            }
            .prefix(limit)
        )
    }
}
