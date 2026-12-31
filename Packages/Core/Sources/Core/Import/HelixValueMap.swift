//
//  HelixValueMap.swift
//  Core
//
//  Phase 3: the one place Helix 1's stored values are translated into NorthTrace's (decision
//  C30ACB09). NorthTrace stores clean values named after what people see, so Helix's old names
//  are mapped here, once, at import, and never decoded anywhere else (no legacy shims).
//  Pure and tested.
//

import Foundation

public nonisolated enum HelixValueMap {

    /// Note types. Meeting was rich text in Helix and Update/Daily were Markdown; the names
    /// from before Helix's own clean-up all became Compose there too.
    public static func noteType(_ raw: String) -> NoteType {
        switch raw {
        case "Brainstorm": .brainstorm
        case "Update", "Daily": .note
        default: .compose
        }
    }

    /// Whether Helix stored this note's text as RTF (Compose and Meeting) rather than Markdown.
    public static func isRichText(noteType raw: String) -> Bool {
        noteType(raw) == .compose
    }

    /// Task priorities keep their numbers (1 urgent … 4 low); anything else is the default.
    public static func priority(_ raw: Int) -> TaskPriority {
        TaskPriority(rawValue: raw) ?? .defaultPriority
    }

    public static func planStatus(_ raw: String) -> BuildStatus {
        switch raw {
        case "Idea": .idea
        case "Draft": .shaping
        case "Active": .building
        case "Hardening": .hardening
        case "Paused": .paused
        case "Shipped": .shipped
        default: .defaultStatus
        }
    }

    public static func decisionStatus(_ raw: String) -> DecisionStatus {
        switch raw {
        case "Superseded": .replaced
        case "Revoked": .withdrawn
        default: .inEffect
        }
    }

    public static func issueStatus(_ raw: String) -> IssueStatus {
        switch raw {
        case "Investigating": .investigating
        case "Resolved": .resolved
        default: .open
        }
    }

    public static func severity(_ raw: Int) -> IssueSeverity {
        IssueSeverity(rawValue: raw) ?? .defaultSeverity
    }

    public static func releaseKind(_ raw: String) -> ReleaseKind {
        switch raw {
        case "Update": .update
        case "Hotfix": .hotfix
        default: .firstRelease
        }
    }

    public static func releaseStage(_ raw: String) -> ReleaseStage {
        switch raw {
        case "Beta": .beta
        case "Ready to Submit": .readyToSubmit
        default: .preparing
        }
    }

    public static func reviewOutcome(_ raw: String) -> ReviewOutcome {
        switch raw {
        case "Approved": .approved
        case "Rejected": .rejected
        case "Metadata Rejected": .metadataRejected
        default: .inReview
        }
    }

    public static func captureKind(_ raw: String?) -> CaptureKind {
        raw.flatMap(CaptureKind.init(rawValue:)) ?? .defaultKind
    }

    public static func hardeningCheck(_ raw: String?) -> HardeningCheck? {
        raw.flatMap(HardeningCheck.init(rawValue:))
    }

    /// The day a `yyyy-MM-dd` key stands for, at noon in `calendar` (so no time zone moves it
    /// to another day); nil if it isn't such a key.
    public static func day(fromDailyKey key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, key.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) != nil else { return nil }
        let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
        // Reject days that don't exist (2026-02-30 would roll over).
        return date.flatMap { Note.dailyKey(for: $0, calendar: calendar) == key ? $0 : nil }
    }
}
