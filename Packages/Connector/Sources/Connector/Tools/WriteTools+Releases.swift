//
//  WriteTools+Releases.swift
//  Connector
//
//  The write tools for App Store releases and App Review (Phase 9, file 103), from Helix 1's
//  HelixConnectorDevTools.swift. See WriteTools.swift for the rules. Changes from Helix
//  besides those:
//  - Checklist items are ticked (and now unticked) by their id, which get_release lists;
//    Helix matched the English item titles.
//  - A new release's version must not be one the project already has outside the Trash, and
//    the suggested version skips releases in the Trash (`Release.suggestedVersion`).
//  - New: version, kind, extra checklist items, taking plans out, and "not released".
//

import Core
import Foundation
import SwiftData

extension NorthTraceToolbox {

    static var releaseWriteDefinitions: [[String: Any]] {
        let outcomes = ReviewOutcome.allCases.map(\.rawValue)
        return [
            write("create_release", "Create release",
                  "Starts an App Store release for a project, with the next version suggested and the checklist for its kind.",
                  properties: [
                    "project_id": text("Project id."),
                    "kind": oneOf(ReleaseKind.allCases.map(\.rawValue), "Default: firstRelease if the project has none, else update."),
                    "version": text("Version, like 1.2. Default: suggested."), "build_number": text("Build number. Default 1."),
                  ], required: ["project_id"]),
            write("update_release", "Update release",
                  "Updates a release: version, build, kind, stage, target date, What's New, internal notes, checklist, plans, or whether it's live. Ask the user before setting released.",
                  properties: [
                    "id": text("Release id."), "version": text("Version."), "build_number": text("Build number."),
                    "kind": oneOf(ReleaseKind.allCases.map(\.rawValue), "Kind."),
                    "stage": oneOf(ReleaseStage.allCases.map(\.rawValue), "Stage before App Review."),
                    "target_date": text("YYYY-MM-DD, or empty to clear."),
                    "whats_new": text("Public What's New (at most \(WhatsNewDraft.characterLimit) characters)."),
                    "internal_notes": text("Private notes."),
                    "check_item_ids": ids("Checklist item ids to tick (from get_release)."),
                    "uncheck_item_ids": ids("Checklist item ids to untick."),
                    "add_checklist_items": ["type": "array", "items": ["type": "string"], "description": "New checklist items, by title."],
                    "add_plan_ids": ids("Build plans this release ships."), "remove_plan_ids": ids("Build plans to take out."),
                    "released": flag("true: live on the App Store. false: not released after all."),
                  ], required: ["id"]),
            write("record_review_submission", "Record App Review submission",
                  "Records a trip through App Review for the release's current build. A rejection also logs a High issue unless create_issue is false. Ask the user first.",
                  properties: [
                    "release_id": text("Release id."), "outcome": oneOf(outcomes, "Default inReview."),
                    "guidelines": text("Guideline numbers Apple cited, like '2.1, 5.1.1'."),
                    "apple_message": text("Apple's message, word for word."), "create_issue": flag("Default true for a rejection."),
                  ], required: ["release_id"]),
            write("set_review_outcome", "Update App Review result",
                  "Sets the outcome of a submission (from get_release) and records Apple's message or how a rejection was dealt with. Ask the user first.",
                  properties: [
                    "submission_id": text("Submission id."), "outcome": oneOf(outcomes, "New outcome."),
                    "guidelines": text("Guideline numbers."), "apple_message": text("Apple's message."),
                    "resolution": text("What was changed or replied."),
                    "create_issue": flag("Log a High issue for a new rejection. Default true."),
                  ], required: ["submission_id"]),
        ]
    }

    func callReleaseWrite(_ name: String, _ args: ConnectorArguments) throws -> String? {
        switch name {
        case "create_release": try createRelease(args)
        case "update_release": try updateRelease(args)
        case "record_review_submission": try recordSubmission(args)
        case "set_review_outcome": try setReviewOutcome(args)
        default: nil
        }
    }

    private func outcome(_ args: ConnectorArguments) throws -> ReviewOutcome? {
        try args.choice("outcome", ReviewOutcome.self, displayName: \.displayName)
    }

    private func liveVersions(in project: Project?, excluding release: Release? = nil) -> [String] {
        (project?.releases ?? []).filter { !$0.isInTrash && $0 !== release }.map(\.version)
    }

    // MARK: - Releases

    private func createRelease(_ args: ConnectorArguments) throws -> String {
        let project = try writable(Project.self, id: args.requiredUUID("project_id"), label: "project")
        let existing = liveVersions(in: project)
        let kind = try args.choice("kind", ReleaseKind.self, displayName: \.displayName)
            ?? (existing.isEmpty ? .firstRelease : .update)
        let version = args.string("version") ?? Release.suggestedVersion(in: project, kind: kind)
        guard !existing.contains(version) else {
            throw ConnectorToolError.failed("\(project.title) already has a release \(version).")
        }
        return try change("Create Release") {
            guard let release = Release.makeNew(version: version, buildNumber: args.string("build_number") ?? "1",
                                                kind: kind, project: project, context: context) else { return "" }
            return "Created \(kind.displayName) \(release.displayTitle) (id: \(release.id)) for \(project.title) with a \(release.sortedChecklist.count)-item checklist."
        }
    }

    private func updateRelease(_ args: ConnectorArguments) throws -> String {
        let release = try writable(Release.self, id: args.requiredUUID("id"), label: "release")
        let version = args.text("version")
        if let version {
            guard !version.isEmpty else { throw ConnectorToolError.failed("version can't be empty.") }
            guard !liveVersions(in: release.project, excluding: release).contains(version) else {
                throw ConnectorToolError.failed("The project already has a release \(version).")
            }
        }
        let kind = try args.choice("kind", ReleaseKind.self, displayName: \.displayName)
        let stage = try args.choice("stage", ReleaseStage.self, displayName: \.displayName)
        let whatsNew = args.untrimmedText("whats_new")
        if let whatsNew, WhatsNewDraft.isOverLimit(whatsNew) {
            throw ConnectorToolError.failed("What's New is \(whatsNew.count) characters; the App Store allows \(WhatsNewDraft.characterLimit).")
        }
        let target = try args.optionalDate("target_date")
        let items = release.sortedChecklist
        func checklistItems(_ key: String) throws -> [ReleaseChecklistItem] {
            try args.uuidArray(key).map { id in
                guard let item = items.first(where: { $0.id == id }) else {
                    throw ConnectorToolError.failed("No checklist item \(id) on \(release.displayTitle). get_release lists them.")
                }
                return item
            }
        }
        let tick = try checklistItems("check_item_ids")
        let untick = try checklistItems("uncheck_item_ids")
        let newItems = args.stringArray("add_checklist_items").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let added = try args.uuidArray("add_plan_ids").map { try writable(BuildPlan.self, id: $0, label: "build plan") }
        let removed = try args.uuidArray("remove_plan_ids").map { try ConnectorFormat.find(BuildPlan.self, id: $0, in: context, label: "build plan") }
        return try change("Edit Release") {
            let date = now()
            var changed: [String] = []
            if let version { release.setVersion(version, at: date); changed.append("version") }
            if let build = args.string("build_number") { release.setBuildNumber(build, at: date); changed.append("build") }
            if let kind { release.setKind(kind, at: date); changed.append("kind") }
            if let stage { release.setStage(stage, at: date); changed.append("stage") }
            if let target { release.setTargetDate(target, at: date); changed.append("target date") }
            if let whatsNew { release.setWhatsNew(whatsNew, at: date); changed.append("What's New") }
            if let notes = args.untrimmedText("internal_notes") { release.setInternalNotes(notes, at: date); changed.append("internal notes") }
            for item in tick { item.setDone(true, at: date) }
            for item in untick { item.setDone(false, at: date) }
            if !tick.isEmpty || !untick.isEmpty { changed.append("checklist") }
            for title in newItems { _ = release.makeChecklistItem(titled: title) }
            if !newItems.isEmpty { changed.append("new checklist items") }
            for plan in added { release.include(plan) }
            for plan in removed { release.exclude(plan) }
            if !added.isEmpty || !removed.isEmpty { changed.append("plans") }
            if let released = args.optionalBool("released") {
                if released, release.releasedAt == nil { release.markReleased(at: date) }
                if !released { release.markNotReleased(at: date) }
                changed.append("released")
            }
            guard !changed.isEmpty else { return Self.updated([], on: release.displayTitle) }
            return Self.updated(changed, on: release.displayTitle) + " It's \(release.status.displayName)."
        }
    }

    // MARK: - App Review

    private func recordSubmission(_ args: ConnectorArguments) throws -> String {
        let release = try writable(Release.self, id: args.requiredUUID("release_id"), label: "release")
        let result = try outcome(args) ?? .inReview
        return try change("Record Submission") {
            let date = now()
            let submission = release.recordSubmission(at: date)
            if let guidelines = args.string("guidelines") { submission.setGuidelines(guidelines, at: date) }
            if let message = args.untrimmedText("apple_message") { submission.setAppleMessage(message, at: date) }
            submission.decide(result, at: date)
            var message = "Recorded App Review submission (id: \(submission.id)) for \(release.displayTitle): \(result.displayName)."
            if result.isRejection, args.optionalBool("create_issue") ?? true {
                let issue = release.makeIssue(from: submission)
                message += " Logged High issue “\(issue.title)” (id: \(issue.id))."
            }
            return message
        }
    }

    private func setReviewOutcome(_ args: ConnectorArguments) throws -> String {
        let submission = try writable(ReviewSubmission.self, id: args.requiredUUID("submission_id"), label: "App Review submission")
        guard let release = submission.release, !release.isInTrash else {
            throw ConnectorToolError.failed("That submission's release is in the Trash.")
        }
        let newOutcome = try outcome(args)
        return try change("Edit Submission") {
            let date = now()
            let wasRejection = submission.outcome.isRejection
            if let guidelines = args.string("guidelines") { submission.setGuidelines(guidelines, at: date) }
            if let message = args.untrimmedText("apple_message") { submission.setAppleMessage(message, at: date) }
            if let resolution = args.string("resolution") { submission.resolve(with: resolution, at: date) }
            if let newOutcome { submission.decide(newOutcome, at: date) }
            release.touch(at: date)
            var message = "The submission is now \(submission.outcome.displayName)."
            if submission.outcome.isRejection, !wasRejection, args.optionalBool("create_issue") ?? true {
                let issue = release.makeIssue(from: submission)
                message += " Logged High issue “\(issue.title)” (id: \(issue.id))."
            }
            return message
        }
    }
}
