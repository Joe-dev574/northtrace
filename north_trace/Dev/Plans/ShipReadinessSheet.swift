//
//  ShipReadinessSheet.swift
//  north_trace
//
//  Ported from Helix 1's Views/Dev/ShipReadinessSheet.swift (Phase 8, file 90): the "Ready to
//  ship?" check shown before a build plan moves to Shipped. It lists what's still open and the
//  Done-when lines as tick boxes. What's open is Core's `ShipReadiness` (tested); the plan
//  screen (file 91) opens it and ships the plan. Changes from Helix:
//  - Ship is enabled only when `ShipReadiness.canShip`: the required sections are filled in
//    and every phase is done, the same gate `BuildPlan.ship()` uses. Helix disabled it for
//    missing sections only, so Ship Anyway could be clicked on a plan with unfinished phases
//    and silently do nothing.
//  - Unfinished phases are listed (decision F46BF1A1); Helix's sheet predated phases.
//  - Ship is the Return-key default only when nothing is open, so Ship Anyway always needs a
//    deliberate click, as in Helix, with `.keyboardShortcut` on a plain button.
//  - A grouped form that sizes itself, colours from Design and the theme, counts set apart
//    from the headings (no "Open issues (3)" built in code).
//  - The Done-when ticks stay for this check only (not stored), as in Helix.
//

import Core
import Design
import SwiftUI

struct ShipReadinessSheet: View {
    let readiness: ShipReadiness
    let ship: () -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    /// Ticks for the Done-when lines, for this check only.
    @State private var ticked: Set<Int> = []

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        Form {
            Section {
                if readiness.isClear {
                    Label("Nothing is left open. Check the Done-when lines, then ship.", systemImage: "checkmark.seal")
                        .foregroundStyle(theme.tint)
                } else if !readiness.canShip {
                    Label("Fill in the required sections and finish every phase before shipping.",
                          systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.attention)
                } else {
                    Label("A few things are still open. Ship anyway, or go back and close them.",
                          systemImage: "exclamationmark.circle")
                        .foregroundStyle(theme.secondaryText)
                }
            } header: {
                Text("Ready to Ship?").font(.headline)
            }

            if !readiness.missingSections.isEmpty {
                group(Text("Fill In Before Shipping"), count: readiness.missingSections.count) {
                    ForEach(readiness.missingSections, id: \.self) { section in
                        Label(section.displayName, systemImage: "square.dashed")
                    }
                }
            }
            if !readiness.unfinishedPhases.isEmpty {
                group(Text("Unfinished Phases"), count: readiness.unfinishedPhases.count) {
                    ForEach(Array(readiness.unfinishedPhases.enumerated()), id: \.offset) { _, phase in
                        Label(phase, systemImage: "square.stack.3d.up")
                    }
                }
            }
            if !readiness.openIssues.isEmpty {
                group(Text("Open Issues"), count: readiness.openIssues.count) {
                    ForEach(Array(readiness.openIssues.enumerated()), id: \.offset) { _, issue in
                        Label {
                            Text(issue.title)
                        } icon: {
                            Image(systemName: issue.severity.systemImage)
                                .foregroundStyle(issue.severity.tint(theme))
                                .accessibilityLabel(issue.severity.displayName)
                        }
                    }
                }
            }
            if !readiness.openTasks.isEmpty {
                group(Text("Unfinished Tasks"), count: readiness.openTasks.count) {
                    ForEach(Array(readiness.openTasks.enumerated()), id: \.offset) { _, title in
                        Label(title, systemImage: "circle")
                    }
                }
            }
            if !readiness.openQuestions.isEmpty {
                group(Text("Unanswered Questions"), count: readiness.openQuestions.count,
                      footer: Text("Mark a question answered by starting its line with - [x].")) {
                    ForEach(Array(readiness.openQuestions.enumerated()), id: \.offset) { _, question in
                        Label(question, systemImage: "questionmark.circle")
                    }
                }
            }
            if !readiness.doneCriteria.isEmpty {
                group(Text("Done When"), count: readiness.doneCriteria.count) {
                    ForEach(Array(readiness.doneCriteria.enumerated()), id: \.offset) { index, criterion in
                        Toggle(criterion, isOn: Binding(get: { ticked.contains(index) }, set: { on in
                            if on { ticked.insert(index) } else { ticked.remove(index) }
                        }))
                        .toggleStyle(.checkbox)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .bottom) {
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                if readiness.isClear {
                    Button("Ship", action: shipAndClose)
                        .keyboardShortcut(.defaultAction)
                } else {
                    // No Return shortcut: shipping with things open takes a deliberate click.
                    Button("Ship Anyway", action: shipAndClose)
                        .disabled(!readiness.canShip)
                }
            }
            .padding(Spacing.md)
        }
        .frame(minWidth: 460, minHeight: 360)
    }

    private func shipAndClose() {
        ship()
        dismiss()
    }

    private func group<Content: View>(_ title: Text, count: Int, footer: Text? = nil,
                                      @ViewBuilder content: () -> Content) -> some View {
        Section {
            content()
        } header: {
            HStack {
                title
                Spacer()
                Text(count, format: .number).monospacedDigit()
            }
        } footer: {
            if let footer { footer.font(.caption) }
        }
    }
}
