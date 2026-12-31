//
//  ReviewSubmission.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 28). Changes from Helix:
//  - The waiting outcome is named after what people see, `inReview` (Helix stored "Pending" and
//    showed "In Review", the mismatch decision FA49C76F removes). Stored values match the names.
//  - The shared SyncedRecord fields (Helix had no createdAt or updatedAt), and the outcome is
//    changed only through `decide(_:at:)` and the resolution through `resolve(with:at:)`.
//  - The issue title is translatable (one string for a single guideline, one for several);
//    Helix built "Guideline\(count == 1 ? "" : "s")" by hand in English.
//  - PastRejection keys an uncited rejection as `nil`, not the English word "Unspecified".
//

import Foundation
import SwiftData

/// Apple's answer to one App Review submission.
public nonisolated enum ReviewOutcome: String, Codable, CaseIterable, Identifiable, Sendable {
    // Raw values are stored. Never rename them; ReviewOutcomeTests locks them.
    case inReview
    case approved
    case rejected
    /// Fixed in App Store Connect without a new build (screenshots, text…).
    case metadataRejected

    public static let defaultOutcome = ReviewOutcome.inReview

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .inReview:         String(localized: "In Review", bundle: .module)
        case .approved:         String(localized: "Approved", bundle: .module)
        case .rejected:         String(localized: "Rejected", bundle: .module)
        case .metadataRejected: String(localized: "Metadata Rejected", bundle: .module)
        }
    }

    public var systemImage: String {
        switch self {
        case .inReview:         "hourglass"
        case .approved:         "checkmark.circle.fill"
        case .rejected:         "xmark.octagon.fill"
        case .metadataRejected: "doc.badge.ellipsis"
        }
    }

    public var isRejection: Bool { self == .rejected || self == .metadataRejected }
}

/// One trip through App Review for a release. A version can be submitted several times
/// (rejected → fixed → resubmitted), so each attempt is its own record: the build, the outcome,
/// the guidelines Apple cited, Apple's message, and how it was resolved.
@Model
public nonisolated final class ReviewSubmission: SyncedRecord {
    public var id: UUID = UUID()
    public var submittedAt: Date = Date.now
    public var buildNumber: String = ""
    /// The stored `ReviewOutcome`. Use `outcome` / `decide(_:at:)`.
    public private(set) var outcomeRawValue: String = ReviewOutcome.defaultOutcome.rawValue
    /// When Apple's answer arrived; `nil` while in review.
    public private(set) var decidedAt: Date?
    /// Guideline numbers Apple cited, for example "2.1, 5.1.1".
    public var guidelines: String = ""
    /// Apple's message, pasted as written.
    public var appleMessage: String = ""
    /// What was changed or replied.
    public var resolution: String = ""
    /// When the rejection was dealt with; `nil` while it's still to do.
    public private(set) var resolvedAt: Date?

    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now
    public var deletedAt: Date?

    /// The release this submission belongs to. Set by `Release.recordSubmission(at:)`.
    public internal(set) var release: Release?

    public init(submittedAt: Date = .now, buildNumber: String) {
        self.submittedAt = submittedAt
        self.buildNumber = buildNumber
        self.createdAt = submittedAt
        self.updatedAt = submittedAt
    }

    public var outcome: ReviewOutcome {
        ReviewOutcome(rawValue: outcomeRawValue) ?? .defaultOutcome
    }

    /// Records Apple's answer; back to In Review clears the date.
    public func decide(_ newOutcome: ReviewOutcome, at date: Date = .now) {
        guard newOutcome != outcome else { return }
        outcomeRawValue = newOutcome.rawValue
        decidedAt = newOutcome == .inReview ? nil : date
        touch(at: date)
    }

    /// Records how the rejection was dealt with. `nil` keeps the current text.
    public func resolve(with summary: String? = nil, at date: Date = .now) {
        if let summary { resolution = summary }
        if resolvedAt == nil { resolvedAt = date }
        touch(at: date)
    }

    /// Marks the rejection as not dealt with yet; the resolution text is kept.
    public func reopen(at date: Date = .now) {
        guard resolvedAt != nil else { return }
        resolvedAt = nil
        touch(at: date)
    }

    /// Guideline numbers as a list ("2.1, 5.1.1" → ["2.1", "5.1.1"]).
    public var guidelineList: [String] { Self.parseGuidelines(guidelines) }

    public static func parseGuidelines(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == "," || $0 == ";" || $0.isWhitespace })
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .")) }
            .filter { !$0.isEmpty }
    }

    /// The title of the issue made from a rejection: "App Review: Guideline 2.1",
    /// "App Review: Guidelines 2.1, 5.1.1", or "App Review rejection" with none cited.
    public var issueTitle: String {
        let list = guidelineList
        guard !list.isEmpty else { return String(localized: "App Review rejection", bundle: .module) }
        // Two strings rather than a plural variant: the count isn't shown, so the catalog can't
        // pluralise on it (Apple's guidance for this case).
        if list.count == 1, let guideline = list.first {
            return String(localized: "App Review: Guideline \(guideline)", bundle: .module)
        }
        let joined = list.joined(separator: ", ")
        return String(localized: "App Review: Guidelines \(joined)", bundle: .module)
    }
}

/// A guideline a project was rejected under before, shown on later releases' checklists as
/// "Rejected before: double-check".
public nonisolated struct PastRejection: Equatable, Identifiable, Sendable {
    /// The guideline number, or `nil` when Apple's rejection cited none.
    public let guideline: String?
    public let version: String
    public let date: Date
    public var id: String { "\(guideline ?? "")-\(version)" }

    /// Rejections from the project's *other* releases, newest first, one per guideline (its
    /// most recent occurrence). Trashed releases and submissions don't count.
    public static func reminders(for release: Release) -> [PastRejection] {
        guard let project = release.project else { return [] }
        var latest: [String?: PastRejection] = [:]
        for other in project.releases ?? [] where other !== release && !other.isInTrash {
            for submission in other.submissions ?? [] where submission.outcome.isRejection && !submission.isInTrash {
                let date = submission.decidedAt ?? submission.submittedAt
                let guidelines: [String?] = submission.guidelineList.isEmpty ? [nil] : submission.guidelineList
                for guideline in guidelines {
                    if let existing = latest[guideline], existing.date >= date { continue }
                    latest[guideline] = PastRejection(guideline: guideline, version: other.version, date: date)
                }
            }
        }
        return latest.values.sorted { $0.date > $1.date }
    }
}
