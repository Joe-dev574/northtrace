//
//  DevTrashConfirmation.swift
//  north_trace
//
//  The rework of Helix 1's Views/Dev/DevDeletion.swift (Phase 8, file 96): the question asked
//  before a build plan, issue, decision or release goes to the Trash, and what it says (decision
//  4AA28E6E: Dev items are discarded on purpose, never by a status change). Changes from Helix:
//  - It moves to the Trash (Core's `DevTrash`), one named undo step, instead of deleting for
//    good with a snapshot to rebuild from: Undo, or Restore from the Trash for 7 days.
//  - What goes with it comes from Core's `DevTrashSummary` (live items only), worded here with
//    plural forms. Helix built "1 dev tasks are" style sentences in code.
//  - One modifier for every Dev list and page, which also lets go of the item if it's the one
//    open in the detail column. Helix passed the noun in English ("Delete Plan").
//

import Core
import Design
import SwiftData
import SwiftUI

/// A Dev record waiting on the confirmation.
struct DevTrashRequest: Identifiable {
    let record: any SyncedRecord
    let title: String
    let target: NavigationTarget

    var id: NavigationTarget { target }

    init?(_ record: any SyncedRecord) {
        switch record {
        case let plan as BuildPlan:
            title = plan.title.isEmpty ? String(localized: "Untitled Plan") : plan.title
            target = .plan(plan.id)
        case let issue as IssueLog:
            title = issue.title.isEmpty ? String(localized: "Untitled Issue") : issue.title
            target = .issue(issue.id)
        case let decision as Decision:
            title = decision.title.isEmpty ? String(localized: "Untitled Decision") : decision.title
            target = .decision(decision.id)
        case let release as Release:
            title = release.displayTitle
            target = .release(release.id)
        default:
            return nil
        }
        self.record = record
    }

    /// What the confirmation says goes with it, and what stays.
    var message: Text {
        let comeBack = Text("You can undo this, or restore it from the Trash for \(TrashSchedule.retentionDays) days.")
        let what: Text = switch DevTrashSummary(record) {
        case .plan(let tasks)? where tasks > 0:
            Text("Its \(tasks) tasks go with it. Its issues, decisions, notes and release stay where they are.")
        case .plan?:
            Text("Its issues, decisions, notes and release stay where they are.")
        case .issue?:
            Text("Its plan, project, release and decision stay where they are.")
        case .decision(let issues)? where issues > 0:
            Text("The \(issues) issues it resolved stay, and so does its plan.")
        case .decision?:
            Text("Its plan stays where it is.")
        case .release(let items, let reviews)? where reviews > 0:
            Text("Its checklist of \(items) items and its \(reviews) App Review records go with it. Its build plans and issues stay where they are.")
        case .release(let items, _)?:
            Text("Its checklist of \(items) items goes with it. Its build plans and issues stay where they are.")
        case nil:
            Text(verbatim: "")
        }
        return Text("\(what) \(comeBack)")
    }
}

extension View {
    /// Asks before moving `request`'s record to the Trash; shown while it's set.
    func devTrashConfirmation(_ request: Binding<DevTrashRequest?>) -> some View {
        modifier(DevTrashConfirmation(request: request))
    }
}

private struct DevTrashConfirmation: ViewModifier {
    @Binding var request: DevTrashRequest?

    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        content.confirmationDialog(
            Text("Move “\(request?.title ?? "")” to the Trash?"),
            isPresented: Binding(get: { request != nil }, set: { if !$0 { request = nil } }),
            titleVisibility: .visible,
            presenting: request
        ) { pending in
            Button("Move to Trash", role: .destructive) {
                if router.detail == pending.target { router.show(nil) }
                UndoStep.perform(String(localized: "Move to Trash"), undoManager: context.undoManager) {
                    DevTrash.moveToTrash(pending.record)
                }
                request = nil
            }
            Button("Cancel", role: .cancel) { request = nil }
        } message: { pending in
            pending.message
        }
    }
}
