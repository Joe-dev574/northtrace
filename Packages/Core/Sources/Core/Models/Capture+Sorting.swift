//
//  Capture+Sorting.swift
//  Core
//
//  Phase 2, reworked from Helix 1's "Sort Helix Capture" menu: keep as a task (or file it in a
//  project), turn it into a note, a build plan or an issue, or discard it. Changes from Helix:
//  - One function per action, on the model; Helix cleared `isJunkDrawer` by hand in each of
//    six drop and menu handlers.
//  - Pictures and links are real data: they move to the note, and an issue's pictures go into a
//    note the issue links to by id (`northtrace://note/<id>`), never by title.
//  - As in Helix, a sorted or discarded capture goes to the Trash, so nothing is lost.
//  - Phase 10 (file 112, Helix's QuickCaptureProcessor): each kind suggests what to make
//    (`SortAction.suggested(for:)`), and `sort(as:in:by:at:)` makes it and files it in a project
//    in one call, for the Mac's Capture screen. Nothing is sorted automatically.
//

import Foundation

extension Capture {

    /// Writes a rich-text (Compose) body from plain words and pictures, each picture on a line
    /// of its own. The Mac passes Editor's `NoteBodyEdits.plain(_:pictures:)`; Core can't write
    /// that format itself, because only Editor knows it.
    public typealias RichBody = (_ text: String, _ pictureIDs: [UUID]) -> (content: String, plainText: String)

    /// What a capture can become.
    public nonisolated enum SortAction: String, CaseIterable, Identifiable, Sendable {
        case task, note, plan, issue

        public var id: String { rawValue }

        /// What to offer first for a kind: an idea becomes a build plan at the Idea stage, an
        /// issue an issue, and an inspiration or a note a note. The person always chooses.
        public static func suggested(for kind: CaptureKind) -> SortAction {
            switch kind {
            case .idea: .plan
            case .issue: .issue
            case .inspiration, .note: .note
            }
        }

        public var displayName: String {
            switch self {
            case .task: String(localized: "Task", bundle: .module)
            case .note: String(localized: "Note", bundle: .module)
            case .plan: String(localized: "Build Plan", bundle: .module)
            case .issue: String(localized: "Issue", bundle: .module)
            }
        }

        public var systemImage: String {
            switch self {
            case .task: "checklist"
            case .note: "note.text"
            case .plan: "hammer"
            case .issue: "ant.circle"
            }
        }
    }

    /// Sorts it: makes the item `action` names, files it in `project` (if any), and moves the
    /// capture to the Trash. Returns where the new item is.
    /// With `richBody`, a note shows the capture's pictures in its text (a Compose note).
    @discardableResult
    public func sort(as action: SortAction, in project: Project? = nil,
                     by device: DeviceIdentity, at date: Date = .now,
                     richBody: RichBody? = nil) -> NavigationTarget {
        switch action {
        case .task:
            return .task(makeTask(in: project, at: date).id)
        case .note:
            let note = makeNote(by: device, at: date, richBody: richBody)
            if let project { note.assign(to: project) }
            return .note(note.id)
        case .plan:
            let plan = makePlan(at: date)
            if let project { plan.assign(to: project) }
            return .plan(plan.id)
        case .issue:
            let issue = makeIssue(by: device, at: date, richBody: richBody)
            if let project { issue.assign(to: project) }
            return .issue(issue.id)
        }
    }

    /// The title for a sorted item: the first line, or the kind's name when the text is empty.
    var sortedTitle: String {
        titleLine.isEmpty ? kind.displayName : titleLine
    }

    /// The body plus the links, one per line, for fields that hold text.
    var bodyWithLinks: String {
        ([body] + links).filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// Keeps it as a task, optionally in `project`.
    @discardableResult
    public func makeTask(in project: Project? = nil, at date: Date = .now) -> UserTask {
        let task = UserTask(title: sortedTitle)
        modelContext?.insert(task)
        let details = bodyWithLinks
        task.details = details.isEmpty ? nil : details
        if let project { task.assign(to: project) }
        moveToTrash(at: date)
        return task
    }

    /// Turns it into a note: the first link becomes the note's source, every link stays in its
    /// text, and the pictures move to the note. With `richBody` it's a Compose note whose text
    /// shows each picture; without it (Core's own tests), a Markdown note whose pictures show
    /// only in the inspector.
    @discardableResult
    public func makeNote(by device: DeviceIdentity, at date: Date = .now, richBody: RichBody? = nil) -> Note {
        let pictures = livePictures
        let note = Note(title: sortedTitle, type: richBody == nil ? .note : .compose)
        modelContext?.insert(note)
        for picture in pictures { note.attach(picture) }
        if let richBody {
            let body = richBody(bodyWithLinks, pictures.map(\.id))
            note.edit(content: body.content, plainText: body.plainText, by: device, at: date)
        } else {
            note.edit(markdown: bodyWithLinks, by: device, at: date)
        }
        note.sourceURL = links.first
        self.pictures?.removeAll()
        moveToTrash(at: date)
        return note
    }

    /// Turns it into a build plan at the Idea stage, with the text as its What.
    @discardableResult
    public func makePlan(at date: Date = .now) -> BuildPlan {
        let plan = BuildPlan(title: sortedTitle, status: .idea)
        modelContext?.insert(plan)
        plan.what = bodyWithLinks
        moveToTrash(at: date)
        return plan
    }

    /// Turns it into an issue. With pictures, they go into a note (titled like the issue) that
    /// the issue's notes link to by id, so they're never lost; with `richBody` that note shows
    /// them in its text.
    @discardableResult
    public func makeIssue(by device: DeviceIdentity, at date: Date = .now, richBody: RichBody? = nil) -> IssueLog {
        let issue = IssueLog(title: sortedTitle, notes: bodyWithLinks)
        modelContext?.insert(issue)
        let pictures = livePictures
        if !pictures.isEmpty {
            let note = Note(title: sortedTitle, type: richBody == nil ? .note : .compose)
            modelContext?.insert(note)
            for picture in pictures { note.attach(picture) }
            if let richBody {
                let body = richBody("", pictures.map(\.id))
                note.edit(content: body.content, plainText: body.plainText, by: device, at: date)
            } else {
                note.edit(markdown: "", by: device, at: date)
            }
            self.pictures?.removeAll()
            if let url = SyncResolver.link(toNote: note.id) {
                let label = String(localized: "Pictures", bundle: .module)
                issue.notes = [issue.notes, "[\(label)](\(url.absoluteString))"]
                    .filter { !$0.isEmpty }
                    .joined(separator: "\n\n")
            }
        }
        moveToTrash(at: date)
        return issue
    }

    /// Discards it: it goes to the Trash like everything else, so it can be restored.
    public func discard(at date: Date = .now) {
        moveToTrash(at: date)
    }
}
