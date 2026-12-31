//
//  NoteTaskReviewSheet.swift
//  north_trace
//
//  Ported from Helix 1's NoteTaskReviewSheet.swift and TaskProposalRow.swift (Phase 6,
//  file 78): the review step for tasks found in a note (`NoteTaskExtractor`, Core). Opened from
//  "N tasks found" in the note's status bar. Each row can be left out, have its title edited,
//  and be sent to Reminders or not. Changes from Helix:
//  - Send to Reminders starts off on every row: only the tasks the person chooses go to
//    Reminders (decision 9B6D0BA6). Helix started every row on.
//  - The tasks are made in one named undo step, linked to the note on both sides and in its
//    project, through `Note.makeTasks` (Core, tested). Helix inserted each task and pushed it,
//    or marked it "local only", one by one.
//  - Titles are always editable fields, so there's no edit mode, pencil button or double-click
//    to find (Helix's row was generic, for one caller; it lives here now).
//  - Counts and the Create button use the String Catalog's plural forms (Helix built
//    "Create 1 Task"/"Tasks" in code), and the sheet sizes itself from its content and tokens.
//  - When Reminders sync is off on this Mac, the sheet says so: chosen tasks wait to be sent.
//  Dropped: the empty state (the sheet is only offered when tasks were found) and the header's
//  fixed-size icon tile.
//

import Core
import Design
import SwiftData
import SwiftUI

struct NoteTaskReviewSheet: View {
    let note: Note
    let proposals: [NoteTaskExtractor.Proposal]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(RemindersSync.self) private var reminders
    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue

    /// Seeded once, so the person's edits survive redraws.
    @State private var rows: [ProposalRow.Model] = []

    private var chosen: [ProposalRow.Model] {
        rows.filter { $0.isIncluded && !$0.trimmedTitle.isEmpty }
    }

    var body: some View {
        let theme = WorkspaceTheme(storedValue: storedTheme)
        VStack(alignment: .leading, spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Label("Review Tasks", systemImage: "checklist.unchecked")
                    .font(.headline)
                Text("Found in “\(note.title.isEmpty ? String(localized: "Untitled Note") : note.title)”. Choose the ones to make, and which go to Reminders.")
                    .font(.callout)
                    .foregroundStyle(theme.secondaryText)
            }

            HStack(spacing: Spacing.md) {
                Button("Select All") { setIncluded(true) }
                Button("Select None") { setIncluded(false) }
                Spacer()
                Text("\(chosen.count) of \(rows.count) chosen")
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(theme.secondaryText)
            }
            .buttonStyle(.link)

            ScrollView {
                VStack(spacing: Spacing.xs) {
                    ForEach($rows) { $row in
                        ProposalRow(row: $row, theme: theme)
                    }
                }
            }
            .frame(minHeight: 160)

            if reminders.status != .on, chosen.contains(where: \.sendsToReminders) {
                Label("Reminders sync is off on this Mac, so tasks sent to Reminders wait until it's turned on.",
                      systemImage: "info.circle")
                    .font(.callout)
                    .foregroundStyle(theme.secondaryText)
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(action: create) {
                    if chosen.isEmpty { Text("Create Tasks") } else { Text("Create \(chosen.count) Tasks") }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(chosen.isEmpty)
            }
        }
        .padding(Spacing.lg)
        .frame(minWidth: 520)
        .onAppear {
            guard rows.isEmpty else { return }
            rows = proposals.map { ProposalRow.Model(id: $0.id, title: $0.title, dueDate: $0.dueDate) }
        }
    }

    private func setIncluded(_ included: Bool) {
        for index in rows.indices { rows[index].isIncluded = included }
    }

    private func create() {
        let reviewed = chosen.map {
            Note.ReviewedTask(title: $0.trimmedTitle, dueDate: $0.dueDate, sendsToReminders: $0.sendsToReminders)
        }
        UndoStep.perform(String(localized: "Create Tasks"), undoManager: context.undoManager) {
            note.makeTasks(reviewed)
        }
        // Saved at once, so the new tasks' identities are final and Reminders sync sees them.
        try? context.save()
        dismiss()
    }
}

/// One found task: include it or not, its title, its due date, and Send to Reminders.
private struct ProposalRow: View {
    struct Model: Identifiable {
        let id: String
        var title: String
        let dueDate: Date?
        var isIncluded = true
        var sendsToReminders = false

        var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    @Binding var row: Model
    let theme: WorkspaceTheme

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Toggle(isOn: $row.isIncluded) {
                Text("Make this task")
            }
            .toggleStyle(.checkbox)
            .labelsHidden()
            .accessibilityLabel(Text("Make “\(row.trimmedTitle)”"))

            TextField("Task title", text: $row.title, prompt: Text("Untitled Task"))
                .textFieldStyle(.plain)
                .foregroundStyle(row.isIncluded ? theme.primaryText : theme.secondaryText)

            Group {
                if let dueDate = row.dueDate {
                    Text(dueDate, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
                } else {
                    Text("No date")
                }
            }
            .font(.caption)
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xs / 2)
            .background(theme.tint.opacity(row.dueDate == nil ? 0.06 : 0.15), in: Capsule())
            .foregroundStyle(row.dueDate == nil ? AnyShapeStyle(theme.secondaryText) : AnyShapeStyle(theme.tint))

            Toggle("Send to Reminders", isOn: $row.sendsToReminders)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
                .disabled(!row.isIncluded)
                .help(row.sendsToReminders ? "Goes to the NorthTrace list in Reminders" : "Stays in NorthTrace only")
        }
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, Spacing.xs)
        .background(row.isIncluded ? theme.tint.opacity(0.08) : Color.clear,
                    in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
    }
}
