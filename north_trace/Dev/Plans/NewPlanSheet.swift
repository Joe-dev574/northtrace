//
//  NewPlanSheet.swift
//  north_trace
//
//  Ported from NewBuildPlanSheet in Helix 1's Views/Dev/BuildPlansView.swift (Phase 8,
//  file 92): name a plan, pick a template, and say what and why. Changes from Helix:
//  - Made through `BuildPlan.makeNew` (Core) as one undo step, saved before the window keeps
//    its id; Helix built the plan and the list inserted it.
//  - The template no longer writes its prompts into What and Why (decision 62563E70): they're
//    hints here and on the plan's page, so a templated plan still has to be written up before
//    it can be built. Its starter text for Open questions, Done when and Risks is added when
//    the plan is made (`BuildPlan.apply`).
//  - A grouped form that sizes itself, with a segmented template picker; Helix drew its own
//    header tile, chips, field backgrounds and white-on-tint button.
//

import Core
import Design
import SwiftData
import SwiftUI

struct NewPlanSheet: View {
    /// The project the plan goes in, when it's made from a project or a filtered list.
    var project: Project?
    let created: (BuildPlan) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var title = ""
    @State private var what = ""
    @State private var why = ""
    @State private var template = BuildPlanTemplate.blank
    @FocusState private var titleFocused: Bool

    private var canCreate: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        Form {
            Section {
                Picker("Template", selection: $template) {
                    ForEach(BuildPlanTemplate.allCases) { template in
                        Label(template.displayName, systemImage: template.systemImage).tag(template)
                    }
                }
                TextField("Name", text: $title, prompt: Text("For example, v1.2 Dev Module"))
                    .focused($titleFocused)
                TextField("What I'm building", text: $what,
                          prompt: Text(template.hint(for: .what) ?? PlanSection.what.placeholder), axis: .vertical)
                    .lineLimit(2...6)
                TextField("Why", text: $why,
                          prompt: Text(template.hint(for: .why) ?? PlanSection.why.placeholder), axis: .vertical)
                    .lineLimit(2...6)
            } header: {
                VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                    Text("New Build Plan").font(.headline)
                    Text("A living document for a feature or version, not a ticket.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("You can fill in What and Why later; the plan needs them, and Done when, before it starts building.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom) {
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Create Plan", action: create)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canCreate)
            }
            .padding(Spacing.md)
        }
        .frame(minWidth: 480)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { titleFocused = true }
    }

    private func create() {
        guard canCreate else { return }
        let plan = UndoStep.perform(String(localized: "New Plan"), undoManager: context.undoManager) {
            BuildPlan.makeNew(titled: title, what: what, why: why, template: template, project: project, context: context)
        }
        guard let plan else { return }
        // Saved first, so the plan's identity is final before the window keeps it.
        try? context.save()
        created(plan)
        dismiss()
    }
}
