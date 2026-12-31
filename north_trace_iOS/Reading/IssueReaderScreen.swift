//
//  IssueReaderScreen.swift
//  north_trace_iOS
//
//  One issue on iPhone and iPad, read-only (Phase 10c): its severity and status, where it was
//  logged, its notes and resolution, and the decision that resolved it. New issues come from
//  the phone as Issue captures, sorted on the Mac; issues change on the Mac.
//

import Core
import Design
import SwiftUI

struct IssueReaderScreen: View {
    let issue: IssueLog

    var body: some View {
        List {
            Section {
                Text(issue.title.isEmpty ? String(localized: "Untitled Issue") : issue.title)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                LabeledContent("Severity") {
                    Label(issue.severity.displayName, systemImage: issue.severity.systemImage)
                }
                LabeledContent("Status") {
                    Label(issue.status.displayName, systemImage: issue.status.systemImage)
                }
                if issue.isTechDebt {
                    Label("Tech Debt", systemImage: "hammer")
                        .foregroundStyle(.secondary)
                }
                LabeledContent("Logged", value: issue.createdAt.formatted(date: .abbreviated, time: .omitted))
            }

            if !issue.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Section("Notes") {
                    MarkdownNoteView(markdown: issue.notes)
                }
            }
            if !issue.resolution.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Section("Resolution") {
                    MarkdownNoteView(markdown: issue.resolution)
                }
            }

            let project = issue.project.flatMap { $0.isInTrash ? nil : $0 }
            let plan = issue.plan.flatMap { $0.isInTrash ? nil : $0 }
            let release = issue.release.flatMap { $0.isInTrash ? nil : $0 }
            let decision = issue.decision.flatMap { $0.isInTrash ? nil : $0 }
            if project != nil || plan != nil || release != nil || decision != nil {
                Section("Linked") {
                    if let project { ProjectLink(project: project) }
                    if let plan { PlanLink(plan: plan) }
                    if let release { ReleaseLink(release: release) }
                    if let decision { DecisionLink(decision: decision) }
                }
            }
        }
        .textSelection(.enabled)
        .navigationTitle("Issue")
        .navigationBarTitleDisplayMode(.inline)
    }
}
