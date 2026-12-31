//
//  ReleaseStatus.swift
//  Core
//
//  Ported from Helix 1's Release.swift (Phase 2, file 27, split). Unchanged rule; the labels are
//  translatable.
//

import Foundation

/// What a release's row and badge show. Worked out, never stored.
public nonisolated enum ReleaseStatus: Equatable, Sendable {
    case preparing, beta, readyToSubmit, inReview, rejected, approved, released

    /// The one rule for a release's status: Released if it has a release date; otherwise the
    /// latest App Review outcome; otherwise the stage set by hand.
    public static func derive(stage: ReleaseStage, releasedAt: Date?, latestOutcome: ReviewOutcome? = nil) -> ReleaseStatus {
        if releasedAt != nil { return .released }
        switch latestOutcome {
        case .inReview?:                     return .inReview
        case .rejected?, .metadataRejected?: return .rejected
        case .approved?:                     return .approved
        case nil:                            break
        }
        switch stage {
        case .preparing:     return .preparing
        case .beta:          return .beta
        case .readyToSubmit: return .readyToSubmit
        }
    }

    public var displayName: String {
        switch self {
        case .preparing:     ReleaseStage.preparing.displayName
        case .beta:          ReleaseStage.beta.displayName
        case .readyToSubmit: ReleaseStage.readyToSubmit.displayName
        case .inReview:      ReviewOutcome.inReview.displayName
        case .rejected:      ReviewOutcome.rejected.displayName
        case .approved:      ReviewOutcome.approved.displayName
        case .released:      String(localized: "Released", bundle: .module)
        }
    }

    /// In Review or Rejected: what the Releases badge counts.
    public var needsAttention: Bool { self == .inReview || self == .rejected }

    public var systemImage: String {
        switch self {
        case .preparing:     "hammer"
        case .beta:          "testtube.2"
        case .readyToSubmit: "paperplane"
        case .inReview:      "hourglass"
        case .rejected:      "xmark.octagon.fill"
        case .approved:      "checkmark.circle.fill"
        case .released:      "checkmark.seal.fill"
        }
    }
}
