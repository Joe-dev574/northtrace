//
//  PlanDocumentSections.swift
//  north_trace
//
//  Ported from the document part of Helix 1's Views/Dev/BuildPlanDetailView.swift (Phase 8,
//  file 91): the plan's sections (Context, What, Why, Open questions, Done when, Risks) and its
//  Learnings. Changes from Helix:
//  - Each section is the Markdown editor (file 71) with `[[` links to notes by id; Helix's
//    linked by title. Edits go through `setText(_:of:)` / `setLearnings`, so each is stamped.
//  - An empty section shows the hint of the template the plan was started from
//    (`placeholder(for:)`, decision 62563E70); Helix always showed the section's own hint.
//  - Required sections still empty are marked with a symbol and its accessibility label, not
//    colour alone.
//  - Learnings is a plain String section like the others (Helix stored nil for empty).
//

import Core
import Design
import Editor
import SwiftData
import SwiftUI

struct PlanDocumentSections: View {
    let plan: BuildPlan
    let theme: WorkspaceTheme

    var body: some View {
        ForEach(PlanSection.allCases) { section in
            Section {
                PlanMarkdownField(text: Binding(get: { plan.text(for: section) },
                                                set: { plan.setText($0, of: section) }),
                                  placeholder: plan.placeholder(for: section), minHeight: 90)
                    .id(PlanNextAction.Place.section(section))
            } header: {
                HStack(spacing: Spacing.xs) {
                    Text(section.displayName)
                    if section.isRequired && plan.missingRequiredSections.contains(section) {
                        Image(systemName: "circle.dotted")
                            .foregroundStyle(.attention)
                            .accessibilityLabel("Required, still empty")
                            .help("Required before building and shipping")
                    }
                }
            } footer: {
                if section == .openQuestions
                    && !plan.text(for: section).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("Answered one? Start its line with - [x] and it no longer counts as open.")
                        .font(.caption)
                        .foregroundStyle(theme.secondaryText)
                }
            }
        }

        let looksBack = plan.status == .shipped || plan.status == .paused
        Section {
            PlanMarkdownField(text: Binding(get: { plan.learnings }, set: { plan.setLearnings($0) }),
                              placeholder: looksBack
                                  ? String(localized: "What worked, what didn't, what you'd do differently…")
                                  : String(localized: "Anything worth remembering about how this build is going…"),
                              minHeight: 80)
        } header: {
            Label(looksBack ? "Looking Back" : "Learnings", systemImage: "lightbulb")
        }
    }
}

/// The Markdown editor (`[[` links to notes by id) with a hint while it's empty.
struct PlanMarkdownField: View {
    @Binding var text: String
    let placeholder: String
    var minHeight: CGFloat = 90

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue

    var body: some View {
        GrowingMarkdownTextView(text: $text, minHeight: minHeight, maxHeight: 520,
                                openLink: { router.openNoteLink($0) },
                                suggestNotes: { Note.linkSuggestions(for: $0, in: context) })
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text(placeholder)
                        .foregroundStyle(WorkspaceTheme(storedValue: storedTheme).tertiaryTextColor)
                        .padding(.horizontal, Spacing.xs + 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}
