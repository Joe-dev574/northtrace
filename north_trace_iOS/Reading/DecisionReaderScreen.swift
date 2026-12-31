//
//  DecisionReaderScreen.swift
//  north_trace_iOS
//
//  One decision on iPhone and iPad, read-only (Phase 10c): whether it's still in effect, when
//  it was made, why, what else was considered, and what it replaced, was replaced by and
//  resolved. Decisions are recorded on the Mac (or by Claude through the connector).
//

import Core
import Design
import SwiftUI

struct DecisionReaderScreen: View {
    let decision: Decision

    var body: some View {
        let replaces = (decision.replaces ?? []).filter { !$0.isInTrash }
        let resolved = (decision.resolvedIssues ?? []).filter { !$0.isInTrash }
        List {
            Section {
                Text(decision.title.isEmpty ? String(localized: "Untitled Decision") : decision.title)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                LabeledContent("Status") {
                    Label(decision.status.displayName, systemImage: decision.status.systemImage)
                }
                LabeledContent("Decided", value: decision.decidedAt.formatted(date: .abbreviated, time: .omitted))
            }

            if !decision.rationale.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Section("Why") {
                    MarkdownNoteView(markdown: decision.rationale)
                }
            }
            if !decision.alternatives.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Section("Alternatives") {
                    MarkdownNoteView(markdown: decision.alternatives)
                }
            }

            if let newer = decision.replacedBy, !newer.isInTrash {
                Section("Replaced By") {
                    DecisionLink(decision: newer)
                }
            }
            if !replaces.isEmpty {
                Section("Replaces") {
                    ForEach(replaces) { DecisionLink(decision: $0) }
                }
            }
            if !resolved.isEmpty {
                Section("Resolves") {
                    ForEach(resolved) { IssueLink(issue: $0) }
                }
            }
            if let plan = decision.plan, !plan.isInTrash {
                Section("Build Plan") {
                    PlanLink(plan: plan)
                }
            }
        }
        .textSelection(.enabled)
        .navigationTitle("Decision")
        .navigationBarTitleDisplayMode(.inline)
    }
}
