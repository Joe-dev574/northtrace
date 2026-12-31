//
//  DevHome+Wording.swift
//  Core
//
//  How Dev Home words Core's facts (Phase 8, file 97; moved here from the Mac's
//  DevHomeComponents.swift in Phase 10c so the iPhone and iPad's Dev at a Glance says the same
//  thing). Subtitles are lists formatted for the person's language (`ListFormatStyle`), from
//  `DevAttentionItem.Detail`, `ShipTarget` and review outcomes, with plural forms.
//

import Foundation

/// How Dev Home words Core's facts.
public nonisolated enum DevHomeWording {

    /// Parts joined the way the person's language joins a list.
    public static func join(_ parts: [String]) -> String {
        parts.filter { !$0.isEmpty }.formatted(.list(type: .and, width: .narrow))
    }

    public static func attention(_ detail: DevAttentionItem.Detail) -> String {
        switch detail {
        case .rejected(let guidelines) where guidelines.isEmpty:
            String(localized: "Rejected by App Review: fix and resubmit", bundle: .module)
        case .rejected(let guidelines):
            String(localized: "Rejected under \(guidelines.formatted(.list(type: .and))): fix and resubmit", bundle: .module)
        case .openIssue(let severity, let days):
            join([severity.displayName, String(localized: "open \(days) days", bundle: .module)])
        case .overdue(let days, _, _):
            String(localized: "\(days) days past its target date", bundle: .module)
        case .readyToShip:
            String(localized: "Ready to ship: choose Ship It…", bundle: .module)
        }
    }

    public static func plan(_ plan: BuildPlan) -> String {
        join([
            plan.status.displayName,
            plan.nextAction.map { String(localized: "Next: \($0.label.title)", bundle: .module) } ?? "",
            plan.shipTarget()?.title ?? "",
        ])
    }

    public static func release(_ release: Release, now: Date = .now) -> String {
        if let latest = release.latestSubmission {
            switch latest.outcome {
            case .rejected, .metadataRejected:
                return latest.guidelineList.isEmpty
                    ? String(localized: "Rejected by App Review", bundle: .module)
                    : String(localized: "Rejected under \(latest.guidelineList.formatted(.list(type: .and)))",
                             bundle: .module)
            case .inReview:
                let days = max(0, Calendar.current.dateComponents([.day], from: latest.submittedAt, to: now).day ?? 0)
                return join([String(localized: "In review for \(days) days", bundle: .module),
                             String(localized: "build \(latest.buildNumber)", bundle: .module)])
            case .approved:
                break
            }
        }
        let progress = release.checklistProgress
        return join([
            release.status.displayName,
            release.kind.displayName,
            progress.total > 0 ? String(localized: "\(progress.done) of \(progress.total) checked", bundle: .module) : "",
            release.targetDate.map {
                String(localized: "target \($0.formatted(.dateTime.day().month(.abbreviated)))", bundle: .module)
            } ?? "",
        ])
    }

    /// "NorthTrace 1.1", or the version alone.
    public static func releaseName(_ release: Release) -> String {
        [release.project?.title, release.displayTitle].compactMap { $0 }.joined(separator: " ")
    }
}
