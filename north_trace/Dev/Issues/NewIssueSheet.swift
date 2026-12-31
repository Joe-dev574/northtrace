//
//  NewIssueSheet.swift
//  north_trace
//
//  Ported from Helix 1's Views/Dev/NewIssueSheet.swift (Phase 8, file 88): log an issue
//  before you forget what broke: a title, a severity and whether it's tech debt. Changes from
//  Helix:
//  - The issue is made through `IssueLog.makeNew` (Core) as one undo step, in the list's
//    project when there is one, and saved before the window keeps its id. Helix built the
//    issue and handed it back to each caller to insert.
//  - Severity is a segmented picker with the names written out; Helix showed one-letter
//    circles with the name only on hover.
//  - The tech-debt row is a plain Toggle; Helix drew a whole-row button over a display-only
//    switch to stop it toggling twice.
//  - The sheet sizes itself from a grouped form and the tokens; Helix drew its own header
//    tile, field backgrounds and white-on-tint button.
//

import Core
import Design
import SwiftData
import SwiftUI

struct NewIssueSheet: View {
    /// The project the issue goes in, when it's logged from a project's list.
    var project: Project?
    /// The plan it was found during, when it's logged from a plan's screen (file 91).
    var plan: BuildPlan?
    let created: (IssueLog) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var title = ""
    @State private var severity = IssueSeverity.defaultSeverity
    @State private var isTechDebt = false
    @FocusState private var titleFocused: Bool

    private var canCreate: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        Form {
            Section {
                TextField("Issue", text: $title, prompt: Text("What broke, or what needs fixing?"))
                    .focused($titleFocused)
                    .onSubmit(create)
                Picker("Severity", selection: $severity) {
                    ForEach(IssueSeverity.allCases) { level in
                        Text(level.displayName).tag(level)
                    }
                }
                .pickerStyle(.segmented)
                Toggle(isOn: $isTechDebt) {
                    Text("Tech Debt")
                    Text("Shows it in the Tech Debt list too.")
                }
            } header: {
                VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                    Text("New Issue").font(.headline)
                    Text(project.map { String(localized: "In \($0.title)") } ?? String(localized: "Log it before you forget what broke."))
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
                Button("Log Issue", action: create)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canCreate)
            }
            .padding(Spacing.md)
        }
        .frame(minWidth: 440)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { titleFocused = true }
    }

    private func create() {
        guard canCreate else { return }
        let issue = UndoStep.perform(String(localized: "New Issue"), undoManager: context.undoManager) {
            let issue = IssueLog.makeNew(titled: title, severity: severity, isTechDebt: isTechDebt,
                                         project: project ?? plan?.project, context: context)
            if let plan { issue?.link(to: plan) }
            return issue
        }
        guard let issue else { return }
        // Saved first, so the issue's identity is final before the window keeps it.
        try? context.save()
        created(issue)
        dismiss()
    }
}
