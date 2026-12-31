//
//  DetailColumn.swift
//  north_trace
//
//  Phase 4 (file 43, split): the detail column. It finds the open item by its stable id; when
//  the item is gone (purged, or merged away by duplicate repair) it says so and the router
//  forgets it, instead of reading a deleted model. Each item's own screen replaces the
//  placeholder as it's ported: notes (Phase 5, file 67) and tasks (Phase 6, file 76) so far,
//  the Dev records in Phase 8, captures in Phase 10 (file 112). A trashed item shows `TrashedItemView` (file 80), never its editor.
//

import Core
import SwiftData
import SwiftUI

struct DetailColumn: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context

    var body: some View {
        if let target = router.detail {
            if let record = target.record(in: context), record.isInTrash, let entry = TrashEntry(record) {
                // A trashed item opens read-only, with Restore (Phase 6, file 80).
                TrashedItemView(entry: entry)
            } else if let note = target.record(in: context) as? Note {
                // A new screen (and editing session) for each note, so typing never lands in
                // the note that was open before.
                NoteEditorScreen(note: note, context: context, device: .thisMac)
                    .id(note.id)
            } else if let task = target.record(in: context) as? UserTask {
                // A new screen for each task, so editing never lands in the one open before.
                TaskDetailScreen(task: task)
                    .id(task.id)
            } else if let issue = target.record(in: context) as? IssueLog {
                // A new screen for each issue, so editing never lands in the one open before.
                IssueDetailScreen(issue: issue)
                    .id(issue.id)
            } else if let decision = target.record(in: context) as? Decision {
                DecisionDetailScreen(decision: decision)
                    .id(decision.id)
            } else if let plan = target.record(in: context) as? BuildPlan {
                PlanDetailScreen(plan: plan)
                    .id(plan.id)
            } else if let release = target.record(in: context) as? Release {
                ReleaseDetailScreen(release: release)
                    .id(release.id)
            } else if let capture = target.record(in: context) as? Capture {
                // A capture waiting to be sorted (Phase 10, file 112).
                CaptureDetailScreen(capture: capture)
                    .id(capture.id)
            } else if let record = target.record(in: context) {
                ContentUnavailableView(Self.title(of: record), systemImage: "doc.text")
            } else {
                ContentUnavailableView(
                    "No longer available",
                    systemImage: "square.dashed",
                    description: Text("This item was removed. Choose another from the list.")
                )
                .task(id: target) { router.forget(target) }
            }
        } else {
            ContentUnavailableView(
                "Nothing selected",
                systemImage: "square.dashed",
                description: Text("Choose an item from the list to see it here.")
            )
        }
    }

    private static func title(of record: any SyncedRecord) -> String {
        switch record {
        case let note as Note: note.title
        case let task as UserTask: task.title
        case let capture as Capture: capture.text
        case let project as Project: project.title
        case let folder as Folder: folder.name
        case let plan as BuildPlan: plan.title
        case let issue as IssueLog: issue.title
        case let decision as Decision: decision.title
        case let release as Release: release.displayTitle
        case let constitution as Constitution: constitution.name
        default: ""
        }
    }
}
