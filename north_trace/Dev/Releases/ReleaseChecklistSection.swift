//
//  ReleaseChecklistSection.swift
//  north_trace
//
//  Ported from the checklist part of Helix 1's Views/Dev/ReleaseDetailView.swift (Phase 8,
//  file 94): the release's App Store checklist, with a reminder of the guidelines this
//  project was rejected under before. Changes from Helix:
//  - Ticking goes through `setDone`, which stamps the item and the release; Helix set the
//    flag and stamped only the release.
//  - Removing an item sends it to the Trash, undoable; Helix deleted it for good.
//  - Past rejections are Core's `PastRejection.reminders` (tested), which leaves out trashed
//    releases and submissions. A rejection that cited no guideline says so.
//  - Colours come from the theme and Design.
//

import Core
import Design
import SwiftData
import SwiftUI

struct ReleaseChecklistSection: View {
    let release: Release
    let theme: WorkspaceTheme

    @Environment(\.modelContext) private var context
    @State private var newItem = ""

    var body: some View {
        let progress = release.checklistProgress
        let complete = progress.total > 0 && progress.done == progress.total
        Section {
            pastRejections
            if progress.total > 0 {
                ProgressView(value: Double(progress.done), total: Double(progress.total))
                    .tint(theme.tint)
                    .accessibilityLabel("Checklist")
                    .accessibilityValue(Text("\(progress.done) of \(progress.total) checked"))
            }
            ForEach(release.sortedChecklist) { item in
                Toggle(isOn: Binding(get: { item.isDone }, set: { done in
                    UndoStep.perform(done ? String(localized: "Check Item") : String(localized: "Uncheck Item"),
                                     undoManager: context.undoManager) { item.setDone(done) }
                })) {
                    Text(item.title)
                        .strikethrough(item.isDone, color: theme.secondaryTextColor)
                        .foregroundStyle(item.isDone ? theme.secondaryText : theme.primaryText)
                }
                .toggleStyle(.checkbox)
                .contextMenu {
                    Button("Remove Item", systemImage: "trash", role: .destructive) {
                        UndoStep.perform(String(localized: "Remove Item"), undoManager: context.undoManager) {
                            item.moveToTrash()
                            release.touch()
                        }
                    }
                }
            }
            TextField("Add a Checklist Item", text: $newItem, prompt: Text("Add an item, then press Return"))
                .onSubmit(add)
        } header: {
            HStack {
                Text("App Store Checklist")
                Spacer()
                if progress.total > 0 {
                    Text("\(progress.done) of \(progress.total) checked")
                        .monospacedDigit()
                        .foregroundStyle(complete ? theme.tint : theme.secondaryTextColor)
                } else {
                    Button("Add the \(release.kind.displayName) Checklist") {
                        UndoStep.perform(String(localized: "Add Checklist"), undoManager: context.undoManager) {
                            release.seedChecklist()
                        }
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
    }

    /// Guidelines this project was rejected under in its other releases.
    @ViewBuilder
    private var pastRejections: some View {
        let reminders = PastRejection.reminders(for: release)
        if !reminders.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Label("Rejected before: double-check these", systemImage: "exclamationmark.triangle.fill")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.attention)
                ForEach(reminders) { reminder in
                    Group {
                        if let guideline = reminder.guideline {
                            Text("Guideline \(guideline), version \(reminder.version), \(reminder.date, format: .dateTime.day().month(.abbreviated).year())")
                        } else {
                            Text("No guideline cited, version \(reminder.version), \(reminder.date, format: .dateTime.day().month(.abbreviated).year())")
                        }
                    }
                    .font(.callout)
                    .foregroundStyle(theme.secondaryText)
                }
            }
        }
    }

    private func add() {
        let made = UndoStep.perform(String(localized: "Add Item"), undoManager: context.undoManager) {
            release.makeChecklistItem(titled: newItem)
        }
        if made != nil { newItem = "" }
    }
}
