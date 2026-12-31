//
//  ConstitutionReaderScreen.swift
//  north_trace_iOS
//
//  One Constitution on iPhone and iPad, read-only (Phase 10c): its tech stack, conventions,
//  preferred patterns and constraints, and the plans that follow it. Constitutions are edited
//  in the Mac's Settings ▸ Constitutions.
//

import Core
import Design
import SwiftUI

struct ConstitutionReaderScreen: View {
    let constitution: Constitution

    var body: some View {
        let plans = (constitution.plans ?? []).filter { !$0.isInTrash }.sorted { $0.updatedAt > $1.updatedAt }
        List {
            Section {
                Text(constitution.name)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                if constitution.isDefault {
                    Text("The Default: plans that don't choose a Constitution follow this one.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            part("Tech Stack", constitution.techStack)
            part("Conventions", constitution.conventions)
            part("Preferred Patterns", constitution.preferredPatterns)
            part("Constraints", constitution.constraints)
            if constitution.isEmpty {
                Section {
                    Text("Nothing written yet. Write it in Settings ▸ Constitutions on your Mac.")
                        .foregroundStyle(.secondary)
                }
            }
            if !plans.isEmpty {
                Section("Build Plans") {
                    ForEach(plans) { PlanLink(plan: $0) }
                }
            }
        }
        .textSelection(.enabled)
        .navigationTitle("Constitution")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func part(_ title: LocalizedStringKey, _ text: String) -> some View {
        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Section(title) {
                MarkdownNoteView(markdown: text)
            }
        }
    }
}
