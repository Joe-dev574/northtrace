//
//  TrashRow.swift
//  north_trace
//
//  Phase 6, file 80 (split from Helix 1's Models/TrashView.swift): one item in the Trash, and
//  what the detail column shows for it. Changes from Helix:
//  - The countdown is `TrashSchedule.daysLeft` (Core), the purge's own rule, worded here with
//    plural forms. Helix's footer always said 30 days.
//  - A project, folder or build plan says how many items went to the Trash with it.
//  - Constitutions joined in file 107 (Settings ▸ Constitutions moves them to the Trash).
//  - The Dev records (plans, issues, decisions, releases) joined in file 96, so a trashed one
//    opens read-only here too, never in its editor. A record's parts (plan tasks, phases,
//    checklist items, App Review records) aren't listed: they come back with Undo, or with
//    their plan or release.
//  - A trashed note or task opens read-only, with Restore, instead of in its editor: Helix
//    opened the editor, so a trashed note could be edited while it waited to be deleted.
//

import Core
import Design
import SwiftData
import SwiftUI

/// One item the Trash lists.
struct TrashEntry: Identifiable {
    let target: NavigationTarget
    let record: any SyncedRecord
    let title: String
    let systemImage: String
    /// How many items went to the Trash with it (projects, folders and build plans).
    let contentsCount: Int

    var id: NavigationTarget { target }

    init?(_ record: any SyncedRecord) {
        switch record {
        case let project as Project:
            target = .project(project.id)
            title = project.title
            systemImage = "folder.badge.gearshape"
            contentsCount = project.trashedContents.count
        case let folder as Folder:
            target = .folder(folder.id)
            title = folder.name
            systemImage = "folder"
            contentsCount = folder.trashedContents.count
        case let note as Note:
            target = .note(note.id)
            title = note.title
            systemImage = note.type.icon
            contentsCount = 0
        case let task as UserTask:
            target = .task(task.id)
            title = task.title
            systemImage = "checklist"
            contentsCount = 0
        case let capture as Capture:
            target = .capture(capture.id)
            title = capture.text
            systemImage = "tray.and.arrow.down"
            contentsCount = 0
        case let plan as BuildPlan:
            target = .plan(plan.id)
            title = plan.title
            systemImage = "doc.text.below.ecg"
            contentsCount = plan.trashedContents.count
        case let issue as IssueLog:
            target = .issue(issue.id)
            title = issue.title
            systemImage = "ant.circle"
            contentsCount = 0
        case let decision as Decision:
            target = .decision(decision.id)
            title = decision.title
            systemImage = "bookmark.circle"
            contentsCount = 0
        case let release as Release:
            target = .release(release.id)
            title = release.displayTitle
            systemImage = "shippingbox"
            contentsCount = 0
        case let constitution as Constitution:
            target = .constitution(constitution.id)
            title = constitution.name
            systemImage = "scroll"
            contentsCount = 0
        default:
            return nil
        }
        self.record = record
    }

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? String(localized: "Untitled") : trimmed
    }
}

/// When a trashed item is deleted for good, in words.
enum TrashWording {
    static func countdown(for record: any SyncedRecord, now: Date = .now) -> Text {
        switch record.daysUntilPurge(now: now) ?? 0 {
        case 0: Text("Deletes today")
        case 1: Text("Deletes tomorrow")
        case let days: Text("Deletes in \(days) days")
        }
    }
}

struct TrashRow: View {
    let entry: TrashEntry
    let theme: WorkspaceTheme

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                Text(entry.displayTitle).lineLimit(1)
                HStack(spacing: Spacing.xs) {
                    TrashWording.countdown(for: entry.record)
                    if entry.contentsCount > 0 {
                        Text(verbatim: "·").accessibilityHidden(true)
                        Text("with \(entry.contentsCount) items")
                    }
                }
                .font(.caption)
                .foregroundStyle(theme.secondaryText)
            }
        } icon: {
            Image(systemName: entry.systemImage)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The detail column for a trashed item: what it is, when it goes, and Restore.
struct TrashedItemView: View {
    let entry: TrashEntry

    @Environment(\.modelContext) private var context

    var body: some View {
        ContentUnavailableView {
            Label(entry.displayTitle, systemImage: entry.systemImage)
        } description: {
            VStack(spacing: Spacing.xs) {
                Text("This is in the Trash.")
                TrashWording.countdown(for: entry.record)
                if entry.contentsCount > 0 {
                    Text("Restoring it brings back the \(entry.contentsCount) items that went with it.")
                }
            }
        } actions: {
            Button("Restore") {
                UndoStep.perform(String(localized: "Restore"), undoManager: context.undoManager) {
                    TrashRestore.restore(entry.record)
                }
            }
            .buttonStyle(.borderedProminent)
        }
    }
}
