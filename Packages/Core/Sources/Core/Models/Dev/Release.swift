//
//  Release.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 27), split into this file (the model and its links),
//  ReleaseKind (kind and stage), ReleaseStatus, ReleaseChecklist, SemanticVersion and
//  Release+Notes (What's New and release notes). Changes from Helix:
//  - Stage changes and Mark Released go through the model and touch it; Helix's screens set
//    `stage` and `releasedAt` themselves.
//  - The release's parts (checklist, submissions) cascade: they have no life without it. Its
//    links to plans, issues and its project unlink (decision 9CE7EC8C), so a purged release
//    keeps its issues and plans.
//  - A rejection becomes an issue through `makeIssue(from:)`, which links both sides with the
//    IssueLog domain functions.
//  - Trashed submissions don't count towards the status.
//

import Foundation
import SwiftData

/// An App Store version of a project: the layer above Build Plans. Plans are features; a
/// release bundles shipped plans into a version (1.0, 1.0.1, 1.1…) and follows it from
/// Preparing through Beta and App Review to Released.
@Model
public nonisolated final class Release: SyncedRecord {
    public var id: UUID = UUID()
    /// The marketing version, for example "1.2.0".
    public var version: String = ""
    /// The build number, for example "14".
    public var buildNumber: String = "1"
    /// The stored `ReleaseKind`. Use `kind`.
    public internal(set) var kindRawValue: String = ReleaseKind.defaultKind.rawValue
    /// The stored `ReleaseStage`. Use `stage` / `setStage(_:)`.
    public private(set) var stageRawValue: String = ReleaseStage.defaultStage.rawValue
    public var targetDate: Date?
    /// Set by `markReleased(at:)`; makes the status Released.
    public private(set) var releasedAt: Date?
    /// The public App Store "What's New" text (`WhatsNewDraft.characterLimit`).
    public var whatsNew: String = ""
    /// Private notes about what changed under the hood. Never published.
    public var internalNotes: String = ""
    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now
    public var deletedAt: Date?

    // MARK: Relationships

    @Relationship(deleteRule: .nullify, inverse: \Project.releases)
    public private(set) var project: Project?
    /// Build Plans shipped in this version.
    @Relationship(deleteRule: .nullify, inverse: \BuildPlan.release)
    public internal(set) var plans: [BuildPlan]? = []
    /// Issues found in beta or from App Review rejections.
    @Relationship(deleteRule: .nullify, inverse: \IssueLog.release)
    public internal(set) var issues: [IssueLog]? = []
    /// The App Store checklist; owned by the release.
    @Relationship(deleteRule: .cascade, inverse: \ReleaseChecklistItem.release)
    public internal(set) var checklist: [ReleaseChecklistItem]? = []
    /// Each trip through App Review; owned by the release.
    @Relationship(deleteRule: .cascade, inverse: \ReviewSubmission.release)
    public internal(set) var submissions: [ReviewSubmission]? = []

    public init(
        version: String,
        buildNumber: String = "1",
        kind: ReleaseKind = .defaultKind,
        stage: ReleaseStage = .defaultStage,
        targetDate: Date? = nil,
        createdAt: Date = .now
    ) {
        self.version = version
        self.buildNumber = buildNumber
        self.kindRawValue = kind.rawValue
        self.stageRawValue = stage.rawValue
        self.targetDate = targetDate
        self.createdAt = createdAt
        self.updatedAt = createdAt
    }

    public var kind: ReleaseKind {
        get { ReleaseKind(rawValue: kindRawValue) ?? .defaultKind }
        set {
            guard newValue != kind else { return }
            kindRawValue = newValue.rawValue
            touch()
        }
    }

    public var stage: ReleaseStage {
        ReleaseStage(rawValue: stageRawValue) ?? .defaultStage
    }

    public var status: ReleaseStatus {
        ReleaseStatus.derive(stage: stage, releasedAt: releasedAt, latestOutcome: latestSubmission?.outcome)
    }

    /// "1.2.0 (14)", or just the version without a build number.
    public var displayTitle: String {
        buildNumber.isEmpty ? version : "\(version) (\(buildNumber))"
    }

    public var semanticVersion: SemanticVersion { SemanticVersion(version) }

    // MARK: - Stage

    public func setStage(_ newStage: ReleaseStage, at date: Date = .now) {
        guard newStage != stage else { return }
        stageRawValue = newStage.rawValue
        touch(at: date)
    }

    public func markReleased(at date: Date = .now) {
        releasedAt = date
        touch(at: date)
    }

    /// Undoes Mark Released; the status goes back to the stage or the latest review.
    public func markNotReleased(at date: Date = .now) {
        guard releasedAt != nil else { return }
        releasedAt = nil
        touch(at: date)
    }

    // MARK: - App Review

    /// Submissions, newest first, skipping the Trash.
    public var sortedSubmissions: [ReviewSubmission] {
        (submissions ?? []).filter { !$0.isInTrash }.sorted { $0.submittedAt > $1.submittedAt }
    }

    public var latestSubmission: ReviewSubmission? { sortedSubmissions.first }

    public var rejectionCount: Int { sortedSubmissions.filter { $0.outcome.isRejection }.count }

    /// Records a new trip to App Review for the release's current build.
    @discardableResult
    public func recordSubmission(at date: Date = .now) -> ReviewSubmission {
        let submission = ReviewSubmission(submittedAt: date, buildNumber: buildNumber)
        modelContext?.insert(submission)
        submission.release = self
        submissions.append(submission)
        touch(at: date)
        return submission
    }

    /// Turns a rejection into a High-severity issue linked to this release and its project,
    /// so the fix is tracked like any other bug.
    @discardableResult
    public func makeIssue(from submission: ReviewSubmission) -> IssueLog {
        let issue = IssueLog(title: submission.issueTitle, notes: submission.appleMessage, severity: .high)
        modelContext?.insert(issue)
        issue.link(release: self)
        issue.assign(to: project)
        return issue
    }

    // MARK: - Checklist

    public var sortedChecklist: [ReleaseChecklistItem] {
        (checklist ?? []).filter { !$0.isInTrash }.sorted { $0.sortIndex < $1.sortIndex }
    }

    public var checklistProgress: (done: Int, total: Int) {
        let items = sortedChecklist
        return (items.filter(\.isDone).count, items.count)
    }

    /// Adds an item after the existing ones (moving it from any other release).
    public func addChecklistItem(_ item: ReleaseChecklistItem) {
        guard !(checklist ?? []).contains(where: { $0 === item }) else { return }
        item.release?.checklist?.removeAll { $0 === item }
        item.sortIndex = ((checklist ?? []).map(\.sortIndex).max() ?? -1) + 1
        modelContext?.insert(item)
        item.release = self
        checklist.append(item)
        touch()
    }

    /// Adds the kind's checklist, only when the release has none yet.
    public func seedChecklist() {
        guard (checklist ?? []).isEmpty else { return }
        for title in ReleaseChecklistTemplate.titles(for: kind) {
            addChecklistItem(ReleaseChecklistItem(title: title))
        }
    }

    // MARK: - Links (both sides, one place)

    public func assign(to newProject: Project?) {
        project?.releases?.removeAll { $0 === self }
        project = newProject
        if let newProject, !(newProject.releases ?? []).contains(where: { $0 === self }) {
            newProject.releases.append(self)
        }
        touch()
    }

    /// Adds a plan to the plans shipped in this version (moving it from any other release).
    public func include(_ plan: BuildPlan) {
        guard plan.release !== self else { return }
        plan.release?.plans?.removeAll { $0 === plan }
        plan.release = self
        plans.append(plan)
        plan.touch()
        touch()
    }

    public func exclude(_ plan: BuildPlan) {
        guard plan.release === self else { return }
        plans?.removeAll { $0 === plan }
        plan.release = nil
        plan.touch()
        touch()
    }

    // MARK: - Sorting and search

    /// Newest version first; the same version string falls back to the newest created.
    public static func newestFirst(_ lhs: Release, _ rhs: Release) -> Bool {
        let left = lhs.semanticVersion, right = rhs.semanticVersion
        if left != right { return left > right }
        return lhs.createdAt > rhs.createdAt
    }

    /// Every word of `query` in the version, build, kind, notes, project or App Review notes
    /// (so "5.1.1" or a phrase from Apple's message finds the release), via `TextSearch`.
    public func matches(query: String) -> Bool {
        let fields = [version, buildNumber, kind.displayName, whatsNew, internalNotes, project?.title ?? ""]
        let review = sortedSubmissions.flatMap { [$0.guidelines, $0.appleMessage, $0.resolution] }
        return TextSearch.matches(query, in: fields + review)
    }
}
