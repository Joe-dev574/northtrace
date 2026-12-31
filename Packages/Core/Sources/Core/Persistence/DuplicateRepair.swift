//
//  DuplicateRepair.swift
//  Core
//
//  Ported from Helix 1's Services/DuplicateRepair.swift (Phase 2). Changes from Helix:
//  - Every device picks the same keeper. Helix kept `group[0]` for tags (fetch order) and,
//    for models without `updatedAt`, compared creation dates or nothing at all. When two
//    copies tied, Mac A could keep one and delete the other while Mac B did the opposite;
//    sync then applied both deletions and every copy was gone. Here the order is: live before
//    trashed (tags), newest `updatedAt`, oldest `createdAt`, then the id. When two same-id
//    copies still tie exactly, nothing is deleted on this run: the local first copy is touched,
//    so the next run (on any device) sees the same, untied order (decision 7AE99646).
//  - Everything linked to an extra copy moves to the keeper through the models' own
//    both-sides functions, so the copy's lists are empty before it's deleted (a container's
//    links unlink on delete, and a release's parts cascade).
//  - Tags merge by name *and* by id; trashed copies never absorb live ones.
//  - Decisions keep their replacement links; plan tasks keep their hardening key.
//  - The watcher that re-runs the repair after iCloud changes arrives with the sync spike (0.4).
//

import Design
import Foundation
import OSLog
import SwiftData

/// Merges duplicate rows the store can't prevent (iCloud doesn't allow `.unique`): the same
/// item arriving twice, a seed row created on two devices, two tags with one name. For each
/// group it keeps one row, moves everything linked to the others onto it, then deletes the
/// now-empty extras. Nothing linked is lost. Idempotent: with no duplicates it only reads.
@MainActor
public enum DuplicateRepair {

    /// What a run did, by model name.
    public struct Report: Equatable, Sendable {
        /// Extra rows merged away.
        public var merged: [String: Int] = [:]
        /// Groups left for the next run because two copies tied exactly (see the header).
        public var deferred: [String: Int] = [:]
        public var total: Int { merged.values.reduce(0, +) }
    }

    @discardableResult
    public static func run(in context: ModelContext) -> Report {
        var report = Report()
        func pass<T: PersistentModel & SyncedRecord>(_ type: T.Type, merge: (T, T) -> Void) {
            let (merged, deferred) = dedupe(type, in: context, merge: merge)
            let name = String(describing: type)
            if merged > 0 { report.merged[name, default: 0] += merged }
            if deferred > 0 { report.deferred[name, default: 0] += deferred }
        }

        // Parents first, so children move onto kept parents.
        pass(Tag.self, merge: mergeTag)
        let tagsByName = mergeTagsByName(in: context)
        if tagsByName > 0 { report.merged["Tag", default: 0] += tagsByName }
        pass(Project.self, merge: mergeProject)
        pass(Folder.self, merge: mergeFolder)
        pass(Constitution.self, merge: mergeConstitution)
        pass(Release.self, merge: mergeRelease)
        pass(BuildPlan.self, merge: mergeBuildPlan)
        pass(PlanPhase.self, merge: mergePhase)
        pass(Decision.self, merge: mergeDecision)
        pass(Note.self, merge: mergeNote)
        pass(UserTask.self, merge: mergeUserTask)
        pass(IssueLog.self, merge: mergeIssue)
        pass(DevTask.self, merge: mergeDevTask)
        pass(ReleaseChecklistItem.self) { dupe, keeper in
            if keeper.release == nil { dupe.release?.addChecklistItem(keeper) }
        }
        pass(ReviewSubmission.self) { dupe, keeper in
            if keeper.release == nil, let release = dupe.release { move(keeper, to: release) }
        }
        pass(Capture.self) { dupe, keeper in
            // A capture's pictures cascade, so they must leave the copy before it's deleted.
            for picture in dupe.pictures ?? [] { keeper.addPicture(picture) }
        }
        pass(NoteAttachment.self) { dupe, keeper in
            if keeper.note == nil, keeper.capture == nil {
                if let note = dupe.note { note.attach(keeper) } else { dupe.capture?.addPicture(keeper) }
            }
        }

        if report.total > 0 || !report.deferred.isEmpty {
            do {
                try context.save()
            } catch {
                AppLog.sync.error("DuplicateRepair couldn't save: \(String(describing: error), privacy: .public)")
            }
            AppLog.sync.info("DuplicateRepair merged \(report.total) rows: \(String(describing: report.merged), privacy: .public); deferred \(String(describing: report.deferred), privacy: .public)")
        }
        return report
    }

    // MARK: - Choosing the keeper

    /// The same order on every device: newest edit, then oldest creation, then the id.
    static func comesFirst<T: SyncedRecord>(_ lhs: T, _ rhs: T) -> Bool {
        if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
        if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    /// `true` when no rule can tell the two apart (same id, same dates).
    static func isExactTie<T: SyncedRecord>(_ lhs: T, _ rhs: T) -> Bool {
        lhs.id == rhs.id && lhs.updatedAt == rhs.updatedAt && lhs.createdAt == rhs.createdAt
    }

    /// Groups `T` by id; in each group keeps the first row and merges the others into it, then
    /// deletes them. Returns (rows merged away, groups deferred because of an exact tie).
    private static func dedupe<T: PersistentModel & SyncedRecord>(
        _ type: T.Type,
        in context: ModelContext,
        merge: (_ dupe: T, _ keeper: T) -> Void
    ) -> (merged: Int, deferred: Int) {
        let rows = (try? context.fetch(FetchDescriptor<T>())) ?? []
        var merged = 0
        var deferred = 0
        for group in Dictionary(grouping: rows, by: \.id).values where group.count > 1 {
            let ordered = group.sorted(by: comesFirst)
            if isExactTie(ordered[0], ordered[1]) {
                // Break the tie for every device: the touched copy is newest everywhere once
                // it syncs, and the next run merges deterministically.
                ordered[0].touch()
                deferred += 1
                continue
            }
            let keeper = ordered[0]
            for dupe in ordered.dropFirst() {
                merge(dupe, keeper)
                context.delete(dupe)
                merged += 1
            }
        }
        return (merged, deferred)
    }

    // MARK: - Tags

    /// Tags with the same (normalised) name and different ids. Live tags win over trashed
    /// ones, then the oldest, then the id, so every device keeps the same one.
    private static func mergeTagsByName(in context: ModelContext) -> Int {
        let tags = (try? context.fetch(FetchDescriptor<Tag>())) ?? []
        var removed = 0
        for group in Dictionary(grouping: tags, by: \.name).values where group.count > 1 {
            let ordered = group.sorted { lhs, rhs in
                if lhs.isInTrash != rhs.isInTrash { return !lhs.isInTrash }
                if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
                return lhs.id.uuidString < rhs.id.uuidString
            }
            let keeper = ordered[0]
            for dupe in ordered.dropFirst() {
                mergeTag(dupe, into: keeper)
                context.delete(dupe)
                removed += 1
            }
        }
        return removed
    }

    private static func mergeTag(_ dupe: Tag, into keeper: Tag) {
        for note in dupe.notes ?? [] { note.removeTag(dupe); note.addTag(keeper) }
        for task in dupe.tasks ?? [] { task.removeTag(dupe); task.addTag(keeper) }
        if keeper.colorHex == nil, let color = dupe.colorHex { keeper.setColor(hex: color) }
    }

    // MARK: - Containers

    private static func mergeProject(_ dupe: Project, into keeper: Project) {
        for task in dupe.tasks ?? [] { task.assign(to: keeper) }
        for note in dupe.notes ?? [] { note.assign(to: keeper) }
        for folder in dupe.folders ?? [] { folder.assign(to: keeper) }
        for plan in dupe.buildPlans ?? [] { plan.assign(to: keeper) }
        for issue in dupe.issues ?? [] { issue.assign(to: keeper) }
        for release in dupe.releases ?? [] { release.assign(to: keeper) }
    }

    private static func mergeFolder(_ dupe: Folder, into keeper: Folder) {
        for child in dupe.children ?? [] where child.id != keeper.id { child.move(to: keeper) }
        for note in dupe.notes ?? [] { note.file(in: keeper) }
        for task in dupe.tasks ?? [] { task.file(in: keeper) }
        if keeper.parent == nil, let parent = dupe.parent, parent.id != keeper.id { keeper.move(to: parent) }
        if keeper.project == nil, let project = dupe.project { keeper.assign(to: project) }
    }

    private static func mergeConstitution(_ dupe: Constitution, into keeper: Constitution) {
        for plan in dupe.plans ?? [] { plan.follow(keeper) }
    }

    private static func mergeRelease(_ dupe: Release, into keeper: Release) {
        for plan in dupe.plans ?? [] { keeper.include(plan) }
        for issue in dupe.issues ?? [] { issue.link(release: keeper) }
        // The release's parts cascade, so they must leave the copy before it's deleted.
        for item in dupe.checklist ?? [] { keeper.addChecklistItem(item) }
        for submission in dupe.submissions ?? [] { move(submission, to: keeper) }
        if keeper.project == nil, let project = dupe.project { keeper.assign(to: project) }
    }

    private static func move(_ submission: ReviewSubmission, to release: Release) {
        submission.release?.submissions?.removeAll { $0 === submission }
        submission.release = release
        if !(release.submissions ?? []).contains(where: { $0 === submission }) {
            release.submissions.append(submission)
        }
    }

    // MARK: - Dev

    private static func mergeBuildPlan(_ dupe: BuildPlan, into keeper: BuildPlan) {
        for task in dupe.tasks ?? [] { keeper.addTask(task) }
        // A plan's phases cascade, so they must leave the copy before it's deleted.
        for phase in dupe.phases ?? [] { keeper.addPhase(phase) }
        for decision in dupe.decisions ?? [] { decision.link(to: keeper) }
        for issue in dupe.issues ?? [] { issue.link(to: keeper) }
        for note in dupe.relatedNotes ?? [] { keeper.link(note) }
        // `setParent` refuses a move that would make a loop; such a child becomes top-level.
        for child in dupe.children ?? [] where child.id != keeper.id { child.setParent(keeper) }
        if keeper.parent == nil, let parent = dupe.parent, parent.id != keeper.id { keeper.setParent(parent) }
        if keeper.constitution == nil, let constitution = dupe.constitution { keeper.follow(constitution) }
        if keeper.project == nil, let project = dupe.project { keeper.assign(to: project) }
        if keeper.release == nil, let release = dupe.release { release.include(keeper) }
    }

    private static func mergePhase(_ dupe: PlanPhase, into keeper: PlanPhase) {
        for task in dupe.tasks ?? [] { keeper.addTask(task) }
        if keeper.plan == nil, let plan = dupe.plan { plan.addPhase(keeper) }
    }

    private static func mergeDecision(_ dupe: Decision, into keeper: Decision) {
        for issue in dupe.resolvedIssues ?? [] { issue.link(decision: keeper) }
        for older in dupe.replaces ?? [] where older.id != keeper.id { older.replace(with: keeper) }
        if keeper.plan == nil, let plan = dupe.plan { keeper.link(to: plan) }
        // The keeper's status wins; only fill a missing replacement link for a Replaced keeper.
        if keeper.status == .replaced, keeper.replacedBy == nil, let newer = dupe.replacedBy, newer.id != keeper.id {
            keeper.replace(with: newer)
        }
    }

    private static func mergeIssue(_ dupe: IssueLog, into keeper: IssueLog) {
        if keeper.plan == nil, let plan = dupe.plan { keeper.link(to: plan) }
        if keeper.decision == nil, let decision = dupe.decision { keeper.link(decision: decision) }
        if keeper.project == nil, let project = dupe.project { keeper.assign(to: project) }
        if keeper.release == nil, let release = dupe.release { keeper.link(release: release) }
    }

    private static func mergeDevTask(_ dupe: DevTask, into keeper: DevTask) {
        if keeper.buildPlan == nil, let plan = dupe.buildPlan { plan.addTask(keeper) }
        if keeper.promotedTask == nil, let task = dupe.promotedTask { keeper.promote(to: task) }
        if keeper.hardeningCheckRawValue == nil { keeper.hardeningCheckRawValue = dupe.hardeningCheckRawValue }
        if keeper.phase == nil, let phase = dupe.phase { phase.addTask(keeper) }
    }

    // MARK: - Notes and tasks

    private static func mergeNote(_ dupe: Note, into keeper: Note) {
        for attachment in dupe.attachments ?? [] { keeper.attach(attachment) }
        for tag in dupe.tags ?? [] { keeper.addTag(tag) }
        for plan in dupe.linkedPlans ?? [] { plan.unlink(dupe); plan.link(keeper) }
        for task in dupe.linkedTasks ?? [] { task.unlink(dupe); task.link(keeper) }
        if keeper.project == nil, let project = dupe.project { keeper.assign(to: project) }
        if keeper.folder == nil, let folder = dupe.folder { keeper.file(in: folder) }
    }

    private static func mergeUserTask(_ dupe: UserTask, into keeper: UserTask) {
        for tag in dupe.tags ?? [] { keeper.addTag(tag) }
        for note in dupe.linkedNotes ?? [] { keeper.link(note) }
        if keeper.project == nil, let project = dupe.project { keeper.assign(to: project) }
        if keeper.folder == nil, let folder = dupe.folder { keeper.file(in: folder) }
        if keeper.promotedFrom == nil, let devTask = dupe.promotedFrom { devTask.promote(to: keeper) }
    }
}
