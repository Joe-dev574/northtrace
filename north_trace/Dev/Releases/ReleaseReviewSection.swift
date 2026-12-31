//
//  ReleaseReviewSection.swift
//  north_trace
//
//  Ported from the App Review part of Helix 1's Views/Dev/ReleaseDetailView.swift (Phase 8,
//  file 94): each trip through App Review, newest first, with what Apple said and what you
//  changed; a rejection can become an issue. Changes from Helix:
//  - Every change is a named undo step through the model (`recordSubmission`, `decide`,
//    `makeIssue(from:)`), and a removed submission goes to the Trash, undoable; Helix deleted
//    it for good after a confirmation.
//  - Create Issue from Rejection saves first, so the new issue's id is final before it opens.
//  - Outcome colours come from the theme and Design; the dates and build are worded once,
//    translatably, instead of being joined with "·" in code.
//

import Core
import Design
import SwiftData
import SwiftUI

struct ReleaseReviewSection: View {
    let release: Release
    let theme: WorkspaceTheme

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @State private var editing: ReviewSubmission?

    var body: some View {
        Section {
            ForEach(release.sortedSubmissions) { submission in
                row(submission)
            }
            Button("Record Submission", systemImage: "paperplane") {
                UndoStep.perform(String(localized: "Record Submission"), undoManager: context.undoManager) {
                    release.recordSubmission()
                }
            }
            .buttonStyle(.borderless)
            .disabled(release.releasedAt != nil)
            .help("Note that build \(release.buildNumber) was sent to App Review")
        } header: {
            Text("App Review")
        } footer: {
            if release.sortedSubmissions.isEmpty {
                Text("Record each submission to App Review. If it's rejected, note the guideline and Apple's message, then resubmit; the whole history stays here.")
                    .font(.caption)
                    .foregroundStyle(theme.secondaryText)
            }
        }
        .sheet(item: $editing) { submission in
            ReviewSubmissionSheet(submission: submission)
        }
    }

    private func row(_ submission: ReviewSubmission) -> some View {
        HStack(alignment: .top, spacing: Spacing.sm) {
            Image(systemName: submission.outcome.systemImage)
                .foregroundStyle(submission.outcome.tint(theme))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(submission.outcome.displayName)
                    .fontWeight(.semibold)
                    .foregroundStyle(submission.outcome.tint(theme))
                Group {
                    if let decided = submission.decidedAt {
                        Text("Build \(submission.buildNumber), submitted \(submission.submittedAt, format: .dateTime.day().month(.abbreviated)), answered \(decided, format: .dateTime.day().month(.abbreviated))")
                    } else {
                        Text("Build \(submission.buildNumber), submitted \(submission.submittedAt, format: .dateTime.day().month(.abbreviated))")
                    }
                }
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
                if !submission.guidelineList.isEmpty {
                    HStack(spacing: Spacing.xs) {
                        ForEach(submission.guidelineList, id: \.self) { guideline in
                            StatusBadge(guideline, tint: submission.outcome.tint(theme))
                        }
                    }
                }
                if !submission.appleMessage.isEmpty {
                    Text(submission.appleMessage)
                        .foregroundStyle(theme.secondaryText)
                        .lineLimit(4)
                        .textSelection(.enabled)
                }
                if !submission.resolution.isEmpty {
                    Label(submission.resolution, systemImage: submission.resolvedAt == nil ? "wrench.and.screwdriver" : "checkmark.circle")
                        .foregroundStyle(submission.resolvedAt == nil ? theme.secondaryTextColor : theme.tint)
                        .lineLimit(3)
                }
            }
            Spacer(minLength: 0)
            menu(submission)
        }
        .accessibilityElement(children: .contain)
    }

    private func menu(_ submission: ReviewSubmission) -> some View {
        Menu {
            if submission.outcome != .approved {
                Button("Mark Approved", systemImage: "checkmark.circle") { decide(submission, .approved) }
            }
            if !submission.outcome.isRejection {
                Button("Mark Rejected…", systemImage: "xmark.octagon") {
                    decide(submission, .rejected)
                    editing = submission
                }
            }
            if submission.outcome != .inReview {
                Button("Back to In Review", systemImage: "hourglass") { decide(submission, .inReview) }
            }
            Divider()
            Button("Edit Details…", systemImage: "pencil") { editing = submission }
            if submission.outcome.isRejection {
                Button("Create Issue from Rejection", systemImage: "ant.circle") {
                    let issue = UndoStep.perform(String(localized: "Create Issue"), undoManager: context.undoManager) {
                        release.makeIssue(from: submission)
                    }
                    // Saved first, so the issue's identity is final before it opens.
                    try? context.save()
                    router.open(.issue(issue.id))
                }
            }
            Divider()
            Button("Move to Trash", systemImage: "trash", role: .destructive) {
                UndoStep.perform(String(localized: "Move to Trash"), undoManager: context.undoManager) {
                    submission.moveToTrash()
                    release.touch()
                }
            }
        } label: {
            Label("Submission Actions", systemImage: "ellipsis.circle")
                .labelStyle(.iconOnly)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func decide(_ submission: ReviewSubmission, _ outcome: ReviewOutcome) {
        UndoStep.perform(String(localized: "Change Outcome"), undoManager: context.undoManager) {
            submission.decide(outcome)
            release.touch()
        }
    }
}
