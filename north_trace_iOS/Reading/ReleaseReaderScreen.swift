//
//  ReleaseReaderScreen.swift
//  north_trace_iOS
//
//  One release on iPhone and iPad, read-only (Phase 10c, "Dev on the go"): where it stands
//  (Core's derived `status`, which follows App Review), its App Review history with Apple's
//  words, the checklist's progress, what's new, and its plans and issues. Submissions and
//  results are recorded on the Mac.
//

import Core
import Design
import SwiftUI

struct ReleaseReaderScreen: View {
    let release: Release

    var body: some View {
        let checklist = release.checklistProgress
        let submissions = release.sortedSubmissions.filter { !$0.isInTrash }
        let plans = (release.plans ?? []).filter { !$0.isInTrash }
        let issues = (release.issues ?? []).filter { !$0.isInTrash }.sorted(by: IssueLog.severityThenNewest)
        List {
            Section {
                Text(release.displayTitle)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                LabeledContent("Status") {
                    Label(release.status.displayName, systemImage: release.status.systemImage)
                        .foregroundStyle(release.status.needsAttention ? AnyShapeStyle(.attention) : AnyShapeStyle(.secondary))
                }
                LabeledContent("Kind", value: release.kind.displayName)
                if let target = release.targetDate {
                    LabeledContent("Target", value: target.formatted(date: .abbreviated, time: .omitted))
                }
                if checklist.total > 0 {
                    LabeledContent("Checklist") {
                        Text("\(checklist.done) of \(checklist.total) done")
                    }
                }
                if let project = release.project, !project.isInTrash {
                    ProjectLink(project: project)
                }
            }

            if !submissions.isEmpty {
                Section("App Review") {
                    ForEach(submissions) { submission in
                        SubmissionReaderRow(submission: submission)
                    }
                }
            }
            if !release.whatsNew.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Section("What's New") {
                    MarkdownNoteView(markdown: release.whatsNew)
                }
            }
            if !plans.isEmpty {
                Section("Build Plans") {
                    ForEach(plans) { PlanLink(plan: $0) }
                }
            }
            if !issues.isEmpty {
                Section("Issues") {
                    ForEach(issues) { IssueLink(issue: $0) }
                }
            }
        }
        .textSelection(.enabled)
        .navigationTitle("Release")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// One App Review submission: its build and date, the outcome, the guidelines Apple cited,
/// Apple's message and how it was resolved.
private struct SubmissionReaderRow: View {
    let submission: ReviewSubmission

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Label(submission.outcome.displayName, systemImage: submission.outcome.systemImage)
                .font(.headline)
                .foregroundStyle(submission.outcome.isRejection ? AnyShapeStyle(.danger) : AnyShapeStyle(.primary))
            Text("Build \(submission.buildNumber), submitted \(submission.submittedAt.formatted(date: .abbreviated, time: .omitted))")
                .font(.caption)
                .foregroundStyle(.secondary)
            if !submission.guidelineList.isEmpty {
                Text("Guidelines: \(submission.guidelineList.formatted(.list(type: .and, width: .narrow)))")
                    .font(.callout)
            }
            if !submission.appleMessage.isEmpty {
                Text(submission.appleMessage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if !submission.resolution.isEmpty {
                Text("Resolution: \(submission.resolution)")
                    .font(.callout)
            }
        }
        .padding(.vertical, Spacing.xs / 2)
    }
}
