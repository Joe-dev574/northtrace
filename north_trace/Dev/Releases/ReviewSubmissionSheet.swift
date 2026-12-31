//
//  ReviewSubmissionSheet.swift
//  north_trace
//
//  Ported from Helix 1's Views/Dev/ReviewSubmissionSheet.swift (Phase 8, file 94): one trip
//  through App Review: the outcome, the guidelines Apple cited, Apple's message (pasted as it
//  came) and what you changed. Edits apply as you type; Done closes. Changes from Helix:
//  - Every field changes through the model (`decide`, `setGuidelines`, `setAppleMessage`,
//    `setResolution`, `resolve` / `reopen`), so the submission is stamped; Helix bound the
//    fields, and stamped neither the submission nor its release.
//  - Apple's message and the fix are plain multi-line fields; Helix drew its own editors.
//  - The outcome colours come from the theme and Design.
//

import Core
import Design
import SwiftData
import SwiftUI

struct ReviewSubmissionSheet: View {
    let submission: ReviewSubmission

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    var body: some View {
        Form {
            Section {
                Picker("Outcome", selection: Binding(get: { submission.outcome }, set: { outcome in
                    UndoStep.perform(String(localized: "Change Outcome"), undoManager: context.undoManager) {
                        submission.decide(outcome)
                        submission.release?.touch()
                    }
                })) {
                    ForEach(ReviewOutcome.allCases) { outcome in
                        Label(outcome.displayName, systemImage: outcome.systemImage).tag(outcome)
                    }
                }
                DatePicker("Submitted", selection: Binding(get: { submission.submittedAt }, set: { submission.setSubmittedAt($0) }),
                           displayedComponents: .date)
                TextField("Build", text: Binding(get: { submission.buildNumber }, set: { submission.setBuildNumber($0) }))
                    .monospacedDigit()
            } header: {
                VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                    Text("App Review Submission").font(.headline)
                    Text("Build \(submission.buildNumber), submitted \(submission.submittedAt, format: .dateTime.day().month(.abbreviated).year())")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            if submission.outcome.isRejection {
                Section("Rejection") {
                    TextField("Guidelines", text: Binding(get: { submission.guidelines }, set: { submission.setGuidelines($0) }),
                              prompt: Text("For example, 2.1, 5.1.1"))
                    TextField("Apple's Message", text: Binding(get: { submission.appleMessage }, set: { submission.setAppleMessage($0) }),
                              prompt: Text("Paste Apple's message as it came"), axis: .vertical)
                        .lineLimit(4...12)
                }
                Section("Your Fix") {
                    TextField("What You Changed", text: Binding(get: { submission.resolution }, set: { submission.setResolution($0) }),
                              prompt: Text("What you changed, or what you replied"), axis: .vertical)
                        .lineLimit(3...8)
                    Toggle("Dealt With", isOn: Binding(get: { submission.resolvedAt != nil }, set: { done in
                        if done { submission.resolve() } else { submission.reopen() }
                    }))
                }
            }
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom) {
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(Spacing.md)
        }
        .frame(minWidth: 480, minHeight: submission.outcome.isRejection ? 520 : 260)
    }
}
