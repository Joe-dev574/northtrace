//
//  IssueLog+Editing.swift
//  Core
//
//  Making and editing an issue from the Mac's issue screens (Phase 8, file 88), taken out of
//  Helix 1's NewIssueSheet.swift and IssueDetailView.swift. Changes from Helix:
//  - One function per edit, each stamping the issue once, so the latest edit wins a sync
//    conflict. Helix's detail screen bound its fields straight to the model, so editing the
//    title, notes or tech-debt flag never moved the issue's edit date.
//  - A new issue is made in one place, with its project, and a blank title makes nothing;
//    Helix's sheet built the issue and each caller inserted it.
//

import Foundation
import SwiftData

extension IssueLog {

    /// A new issue titled `title` (trimmed), optionally in `project`; `nil` for a blank title.
    @MainActor
    public static func makeNew(titled title: String, severity: IssueSeverity = .defaultSeverity,
                               isTechDebt: Bool = false, project: Project? = nil,
                               context: ModelContext) -> IssueLog? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let issue = IssueLog(title: trimmed, severity: severity, isTechDebt: isTechDebt)
        context.insert(issue)
        if let project { issue.assign(to: project) }
        return issue
    }

    public func rename(to newTitle: String, at date: Date = .now) {
        guard newTitle != title else { return }
        title = newTitle
        touch(at: date)
    }

    public func setNotes(_ text: String, at date: Date = .now) {
        guard text != notes else { return }
        notes = text
        touch(at: date)
    }

    public func setResolution(_ text: String, at date: Date = .now) {
        guard text != resolution else { return }
        resolution = text
        touch(at: date)
    }

    public func setTechDebt(_ flagged: Bool, at date: Date = .now) {
        guard flagged != isTechDebt else { return }
        isTechDebt = flagged
        touch(at: date)
    }
}
