//
//  NewDecisionSheet.swift
//  north_trace
//
//  Ported from the New Decision sheet in Helix 1's Views/Dev/DecisionLogView.swift (Phase 8,
//  file 89): record what was decided and why. Changes from Helix:
//  - Made through `Decision.makeNew` (Core) as one undo step, saved before the window keeps
//    its id; Helix built the decision and each caller inserted it.
//  - A grouped form that sizes itself, with the Why field a plain multi-line field; Helix drew
//    its own header tile, field backgrounds and white-on-tint button.
//

import Core
import Design
import SwiftData
import SwiftUI

struct NewDecisionSheet: View {
    /// The plan it's made in, when it's recorded from a plan's screen (file 91).
    var plan: BuildPlan?
    let created: (Decision) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var title = ""
    @State private var rationale = ""
    @FocusState private var titleFocused: Bool

    private var canCreate: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        Form {
            Section {
                TextField("Decision", text: $title, prompt: Text("What did you decide?"))
                    .focused($titleFocused)
                TextField("Why", text: $rationale, prompt: Text("Why this path over the others?"), axis: .vertical)
                    .lineLimit(3...8)
            } header: {
                VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                    Text("New Decision").font(.headline)
                    Text("Record the why: future you will thank you.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom) {
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Record Decision", action: create)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canCreate)
            }
            .padding(Spacing.md)
        }
        .frame(minWidth: 460)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { titleFocused = true }
    }

    private func create() {
        guard canCreate else { return }
        let decision = UndoStep.perform(String(localized: "New Decision"), undoManager: context.undoManager) {
            Decision.makeNew(titled: title, rationale: rationale, plan: plan, context: context)
        }
        guard let decision else { return }
        // Saved first, so the decision's identity is final before the window keeps it.
        try? context.save()
        created(decision)
        dismiss()
    }
}
