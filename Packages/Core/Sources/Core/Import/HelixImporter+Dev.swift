//
//  HelixImporter+Dev.swift
//  Core
//
//  Phase 3: the Dev module's records (see HelixImporter). Stages and statuses are restored as
//  they were, without running the stage gates (they were passed in Helix); every date that
//  sits beside a status (shipped, completed, resolved, decided, released) comes across with it.
//

import Foundation
import SwiftData

extension HelixImporter {

    func importPlans(_ payloads: [HelixArchive.Plan]) {
        plans = existing(BuildPlan.self)
        var created: [HelixArchive.Plan] = []
        for payload in payloads {
            guard plans[payload.id] == nil else { report.count("BuildPlan", imported: false); continue }
            let plan = BuildPlan(title: payload.title)
            plan.id = payload.id
            context.insert(plan)
            plan.what = payload.whatBuilding
            plan.why = payload.whyBuilding
            plan.openQuestions = payload.openQuestions
            plan.doneWhen = payload.doneCriteria
            plan.risks = payload.risks ?? ""
            plan.context = payload.context
            plan.learnings = payload.learnings ?? ""
            plan.targetShipDate = payload.targetShipDate
            plan.commitHash = payload.commitHash
            plan.prURL = payload.prURL
            plan.externalTicketURL = payload.externalTicketURL
            plan.statusRawValue = HelixValueMap.planStatus(payload.statusRaw).rawValue
            plan.shippedAt = payload.shippedAt
            plan.follow(payload.profileID.flatMap { constitutions[$0] })
            if let project = payload.projectID.flatMap({ projects[$0] }) { plan.assign(to: project) }
            for noteID in payload.relatedNoteIDs ?? [] {
                if let note = notes[noteID] { plan.link(note) }
            }
            plans[payload.id] = plan
            created.append(payload)
            dates.append((plan, payload.createdAt, payload.updatedAt))
            report.count("BuildPlan", imported: true)
        }
        // Parents once every plan exists; `setParent` refuses a loop.
        for payload in created {
            if let plan = plans[payload.id], let parent = payload.parentPlanID.flatMap({ plans[$0] }) {
                _ = plan.setParent(parent)
            }
        }
    }

    func importDevTasks(_ payloads: [HelixArchive.DevTask]) {
        let present = existing(DevTask.self)
        for payload in payloads {
            guard present[payload.id] == nil else { report.count("DevTask", imported: false); continue }
            let task = DevTask(title: payload.title, isTechDebt: payload.isTechDebt)
            task.id = payload.id
            context.insert(task)
            task.details = payload.notes
            task.hardeningCheckRawValue = HelixValueMap.hardeningCheck(payload.hardeningKey)?.rawValue
            if let plan = payload.buildPlanID.flatMap({ plans[$0] }) { plan.addTask(task) }
            if payload.isCompleted { task.complete(at: payload.completedAt ?? payload.createdAt) }
            if let promoted = payload.promotedUserTaskID.flatMap({ tasks[$0] }) { task.promote(to: promoted) }
            // Helix dev tasks had no edit date; the last thing known to happen stands in.
            dates.append((task, payload.createdAt, payload.completedAt ?? payload.createdAt))
            report.count("DevTask", imported: true)
        }
    }

    func importDecisions(_ payloads: [HelixArchive.Decision]) {
        decisions = existing(Decision.self)
        for payload in payloads {
            guard decisions[payload.id] == nil else { report.count("Decision", imported: false); continue }
            let decision = Decision(title: payload.title, rationale: payload.rationale, decidedAt: payload.decidedAt)
            decision.id = payload.id
            context.insert(decision)
            decision.alternatives = payload.alternatives ?? ""
            // Helix recorded "replaced" without saying by what (Gains #82), so the status
            // comes across alone; the successor link stays empty.
            decision.statusRawValue = HelixValueMap.decisionStatus(payload.statusRaw).rawValue
            decision.link(to: payload.linkedPlanID.flatMap { plans[$0] })
            decisions[payload.id] = decision
            dates.append((decision, payload.decidedAt, payload.decidedAt))
            report.count("Decision", imported: true)
        }
    }

    func importReleases(_ payloads: [HelixArchive.Release]) {
        releases = existing(Release.self)
        for payload in payloads {
            guard releases[payload.id] == nil else { report.count("Release", imported: false); continue }
            let release = Release(
                version: payload.version,
                buildNumber: payload.buildNumber,
                kind: HelixValueMap.releaseKind(payload.kindRaw),
                stage: HelixValueMap.releaseStage(payload.stageRaw),
                targetDate: payload.targetDate,
                createdAt: payload.createdAt
            )
            release.id = payload.id
            context.insert(release)
            release.whatsNew = payload.whatsNew
            release.internalNotes = payload.internalNotes
            if let releasedAt = payload.releasedAt { release.markReleased(at: releasedAt) }
            if let project = payload.projectID.flatMap({ projects[$0] }) { release.assign(to: project) }
            for planID in payload.planIDs {
                if let plan = plans[planID] { release.include(plan) }
            }
            for item in payload.checklist {
                let entry = ReleaseChecklistItem(title: item.title)
                entry.id = item.id
                release.addChecklistItem(entry)
                entry.sortIndex = item.sortIndex
                if item.isDone { entry.setDone(true, at: payload.updatedAt) }
                dates.append((entry, payload.createdAt, payload.updatedAt))
            }
            for item in payload.submissions ?? [] {
                let submission = ReviewSubmission(submittedAt: item.submittedAt, buildNumber: item.buildNumber)
                submission.id = item.id
                context.insert(submission)
                submission.guidelines = item.guidelines
                submission.appleMessage = item.appleMessage
                submission.resolution = item.resolution
                let outcome = HelixValueMap.reviewOutcome(item.outcomeRaw)
                if outcome != .inReview { submission.decide(outcome, at: item.decidedAt ?? item.submittedAt) }
                if let resolvedAt = item.resolvedAt { submission.resolve(at: resolvedAt) }
                submission.release = release
                release.submissions.append(submission)
                dates.append((submission, item.submittedAt, item.resolvedAt ?? item.decidedAt ?? item.submittedAt))
            }
            releases[payload.id] = release
            dates.append((release, payload.createdAt, payload.updatedAt))
            report.count("Release", imported: true)
        }
    }

    func importIssues(_ payloads: [HelixArchive.Issue]) {
        let present = existing(IssueLog.self)
        for payload in payloads {
            guard present[payload.id] == nil else { report.count("Issue", imported: false); continue }
            let issue = IssueLog(title: payload.title)
            issue.id = payload.id
            context.insert(issue)
            issue.notes = payload.notes
            issue.resolution = payload.resolution ?? ""
            issue.isTechDebt = payload.isTechDebt
            issue.severity = HelixValueMap.severity(payload.severityRaw)
            switch HelixValueMap.issueStatus(payload.statusRaw) {
            case .resolved: issue.resolve(at: payload.resolvedAt ?? payload.createdAt)
            case let status: issue.setStatus(status, at: payload.createdAt)
            }
            issue.link(to: payload.linkedPlanID.flatMap { plans[$0] })
            issue.link(decision: payload.decisionID.flatMap { decisions[$0] })
            if let project = payload.projectID.flatMap({ projects[$0] }) { issue.assign(to: project) }
            issue.link(release: payload.releaseID.flatMap { releases[$0] })
            dates.append((issue, payload.createdAt, payload.resolvedAt ?? payload.createdAt))
            report.count("Issue", imported: true)
        }
    }
}
