//
//  Release+Editing.swift
//  Core
//
//  Making and editing a release and its App Review submissions from the Mac's release screens
//  (Phase 8, file 94), taken out of Helix 1's ReleasesView.swift, ReleaseDetailView.swift and
//  ReviewSubmissionSheet.swift. Changes from Helix:
//  - One function per edit, each stamping what it changed once. Helix bound the fields to the
//    model and stamped the release from `onChange` handlers, so editing a submission's
//    guidelines, Apple's message or the fix never stamped the submission.
//  - A new release is made in one place (`makeNew`): trimmed version and build, its project,
//    and the kind's checklist. A blank version makes nothing.
//  - Checklist items and submissions go to the Trash (undoable) instead of being deleted for
//    good; trashed ones don't count anywhere.
//  - The plans that can be added are the live, started ones in no other release, this
//    release's project first (Helix offered trashed plans too).
//  - Which releases the list shows, grouped by project, is `ReleaseListing` (tested).
//

import Foundation
import SwiftData

extension Release {

    /// A new release of `version` (trimmed) with its kind's checklist, optionally in
    /// `project`; `nil` for a blank version.
    @MainActor
    public static func makeNew(version: String, buildNumber: String = "1", kind: ReleaseKind,
                               project: Project? = nil, context: ModelContext) -> Release? {
        let trimmed = version.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let build = buildNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        let release = Release(version: trimmed, buildNumber: build.isEmpty ? "1" : build, kind: kind)
        context.insert(release)
        if let project { release.assign(to: project) }
        release.seedChecklist()
        return release
    }

    /// The version suggested for a new release of `kind` in `project`: the next after its
    /// newest live release.
    public static func suggestedVersion(in project: Project?, kind: ReleaseKind) -> String {
        let existing = (project?.releases ?? []).filter { !$0.isInTrash }.map(\.version)
        return SemanticVersion.suggested(after: existing, kind: kind)
    }

    public func setVersion(_ value: String, at date: Date = .now) {
        guard value != version else { return }
        version = value
        touch(at: date)
    }

    public func setBuildNumber(_ value: String, at date: Date = .now) {
        guard value != buildNumber else { return }
        buildNumber = value
        touch(at: date)
    }

    public func setKind(_ newKind: ReleaseKind, at date: Date = .now) {
        guard newKind != kind else { return }
        kindRawValue = newKind.rawValue
        touch(at: date)
    }

    public func setTargetDate(_ target: Date?, at date: Date = .now) {
        guard target != targetDate else { return }
        targetDate = target
        touch(at: date)
    }

    public func setWhatsNew(_ text: String, at date: Date = .now) {
        guard text != whatsNew else { return }
        whatsNew = text
        touch(at: date)
    }

    public func setInternalNotes(_ text: String, at date: Date = .now) {
        guard text != internalNotes else { return }
        internalNotes = text
        touch(at: date)
    }

    // MARK: - Plans and issues

    /// Live plans shipped in this version, by title.
    public var livePlans: [BuildPlan] {
        (plans ?? []).filter { !$0.isInTrash }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    /// Live issues found in this version, most severe first, then newest.
    public var liveIssues: [IssueLog] {
        (issues ?? []).filter { !$0.isInTrash }.sorted { lhs, rhs in
            lhs.severity != rhs.severity ? lhs.severity < rhs.severity : lhs.createdAt > rhs.createdAt
        }
    }

    /// Plans that can be added: live, past the Idea stage and in no other live release; this
    /// release's project first, then the most recently edited.
    public func attachablePlans(from plans: [BuildPlan]) -> [BuildPlan] {
        plans
            .filter { !$0.isInTrash && $0.status != .idea && ($0.release == nil || $0.release?.isInTrash == true) }
            .sorted { lhs, rhs in
                let left = lhs.project != nil && lhs.project === project
                let right = rhs.project != nil && rhs.project === project
                return left != right ? left : lhs.updatedAt > rhs.updatedAt
            }
    }

    /// Replaces What's New with one bullet per plan in this release.
    public func draftWhatsNew(at date: Date = .now) {
        setWhatsNew(WhatsNewDraft.draft(fromPlanTitles: livePlans.map(\.title)), at: date)
    }

    // MARK: - Checklist

    /// A new checklist item titled `title` (trimmed) after the others; `nil` for a blank title.
    @MainActor
    @discardableResult
    public func makeChecklistItem(titled title: String) -> ReleaseChecklistItem? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let item = ReleaseChecklistItem(title: trimmed)
        addChecklistItem(item)
        return item
    }
}

extension ReviewSubmission {

    public func setSubmittedAt(_ value: Date, at date: Date = .now) {
        guard value != submittedAt else { return }
        submittedAt = value
        touch(at: date)
    }

    public func setBuildNumber(_ value: String, at date: Date = .now) {
        guard value != buildNumber else { return }
        buildNumber = value
        touch(at: date)
    }

    public func setGuidelines(_ value: String, at date: Date = .now) {
        guard value != guidelines else { return }
        guidelines = value
        touch(at: date)
    }

    public func setAppleMessage(_ value: String, at date: Date = .now) {
        guard value != appleMessage else { return }
        appleMessage = value
        touch(at: date)
    }

    public func setResolution(_ value: String, at date: Date = .now) {
        guard value != resolution else { return }
        resolution = value
        touch(at: date)
    }
}

/// Which releases the releases list shows, grouped by project (Phase 8, file 94).
public nonisolated enum ReleaseListing {

    /// One project's releases (or those in no project, when `project` is `nil`).
    public struct Group: Identifiable {
        public let project: Project?
        public let releases: [Release]

        public var id: UUID? { project?.id }
    }

    /// Live releases matching every word of `query`, grouped by project (A to Z, "No Project"
    /// last), newest version first in each. With `projectID`, that project's releases only.
    @MainActor
    public static func groups(_ releases: [Release], projectID: UUID? = nil, query: String = "") -> [Group] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let shown = releases.filter { release in
            guard !release.isInTrash else { return false }
            if let projectID, release.project?.id != projectID { return false }
            return words.allSatisfy { release.matches(query: $0) }
        }
        let byProject = Dictionary(grouping: shown) { release in
            release.project.flatMap { $0.isInTrash ? nil : $0.id }
        }
        return byProject
            .map { id, releases in
                Group(project: id.flatMap { _ in releases.first?.project }, releases: releases.sorted(by: Release.newestFirst))
            }
            .sorted { lhs, rhs in
                switch (lhs.project, rhs.project) {
                case (nil, _): false
                case (_, nil): true
                case let (left?, right?):
                    left.title.localizedStandardCompare(right.title) == .orderedAscending
                }
            }
    }
}
