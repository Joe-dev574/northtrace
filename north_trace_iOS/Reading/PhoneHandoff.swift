//
//  PhoneHandoff.swift
//  north_trace_iOS
//
//  A tapped Spotlight result on iPhone and iPad (Phase 10d). `PhoneRootView` receives the
//  activity, switches to the Search tab and leaves the item here; Search's split view finds it
//  in the store and opens it in the reader. The result's identifier is the item's link
//  (Core's `SpotlightPlan`).
//

import Core
import Observation
import SwiftData

@MainActor
@Observable
final class PhoneHandoff {
    static let shared = PhoneHandoff()

    /// Waiting for Search to open it; cleared when it does.
    var pending: NavigationTarget?

    /// The waiting item as something the reader opens, found in `context`; clears it.
    func take(in context: ModelContext) -> ReadTarget? {
        guard let target = pending else { return nil }
        pending = nil
        switch target.record(in: context) {
        case let note as Note: return .note(note)
        case let task as UserTask: return .task(task)
        case let project as Project: return .project(project)
        case let plan as BuildPlan: return .plan(plan)
        case let issue as IssueLog: return .issue(issue)
        case let decision as Decision: return .decision(decision)
        case let release as Release: return .release(release)
        case let constitution as Constitution: return .constitution(constitution)
        default: return nil
        }
    }
}
