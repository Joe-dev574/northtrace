//
//  SpotlightPlan.swift
//  Core
//
//  What goes into the system's Spotlight search, and what comes out (Phase 10d), taken out of
//  Helix 1's Services/SpotlightService.swift so it's tested. The app's `SpotlightIndexer` reads
//  the store, asks this, and writes to Core Spotlight. Changes from Helix:
//  - Notes, tasks and projects; the Trash is left out (Helix indexed trashed items, so they
//    still turned up in Spotlight).
//  - What was indexed, and when, is kept between launches (`indexed`), so a launch sends only
//    what changed and removes what was deleted while the app was closed. Helix kept it in
//    memory: every launch re-sent everything, and items deleted while it was closed stayed in
//    Spotlight for good.
//  - Each entry's identifier is the item's own link (`northtrace://note/<id>`), so a result
//    opens through the router. Helix had separate identifiers and URLs, and handed the URL to
//    the window in a notification.
//  - A note's text comes from its stored words (`plainText`, decision BDD0D9DA) and only when
//    the person allows it, as in Helix; otherwise its project and tags. Helix read
//    `markdownContent`, which held a rich-text note's formatting codes.
//  - Facts, not English: an entry carries its due date as a date, and the app words it.
//

import Foundation

/// One item as Spotlight shows it.
public nonisolated struct SpotlightEntry: Equatable, Sendable {
    public enum Kind: Sendable { case note, task, project }

    /// The item's link (`northtrace://…`), also its identifier in Spotlight.
    public let identifier: String
    public let kind: Kind
    public let title: String
    /// A line under the title: the note's words (when allowed), a task's details, a project's
    /// subtitle.
    public let details: String
    public let projectName: String?
    public let dueDate: Date?
    public let keywords: [String]
    /// The item's last change, so an unchanged item isn't sent again.
    public let updatedAt: Date
}

public nonisolated enum SpotlightPlan {

    /// How much of a note's or task's words Spotlight gets.
    public static let detailsLimit = 300

    /// The entries for every live note, task and project. `includesNoteText` lets Spotlight
    /// have a note's words; without it, a note is found by its title, project and tags.
    @MainActor
    public static func entries(notes: [Note], tasks: [UserTask], projects: [Project],
                               includesNoteText: Bool) -> [SpotlightEntry] {
        var entries: [SpotlightEntry] = []
        for note in notes where note.isLive && !note.isInTrash {
            guard let link = NavigationTarget.note(note.id).url?.absoluteString else { continue }
            entries.append(SpotlightEntry(
                identifier: link, kind: .note,
                title: note.title,
                details: includesNoteText ? String(note.plainText.prefix(detailsLimit)) : "",
                projectName: note.project?.title, dueDate: nil,
                keywords: note.liveTags.map(\.name), updatedAt: note.updatedAt))
        }
        for task in tasks where task.isLive && !task.isInTrash {
            guard let link = NavigationTarget.task(task.id).url?.absoluteString else { continue }
            entries.append(SpotlightEntry(
                identifier: link, kind: .task,
                title: task.title,
                details: String((task.details ?? "").prefix(detailsLimit)),
                projectName: task.project?.title, dueDate: task.dueDate,
                keywords: task.liveTags.map(\.name), updatedAt: task.updatedAt))
        }
        for project in projects where project.isLive && !project.isInTrash {
            guard let link = NavigationTarget.project(project.id).url?.absoluteString else { continue }
            entries.append(SpotlightEntry(
                identifier: link, kind: .project,
                title: project.title, details: project.subtitle ?? "",
                projectName: nil, dueDate: nil, keywords: [], updatedAt: project.updatedAt))
        }
        return entries
    }

    /// What to send and what to remove, given what was indexed last (`indexed`: identifier and
    /// the change it was indexed at). Duplicates (two rows with one id, before `DuplicateRepair`
    /// merges them) are sent once, the newest.
    public static func changes(entries: [SpotlightEntry], indexed: [String: Date])
        -> (send: [SpotlightEntry], remove: [String]) {
        let newest = Dictionary(entries.map { ($0.identifier, $0) }) { lhs, rhs in lhs.updatedAt >= rhs.updatedAt ? lhs : rhs }
        let send = newest.values
            .filter { indexed[$0.identifier] != $0.updatedAt }
            .sorted { $0.identifier < $1.identifier }
        let remove = indexed.keys.filter { newest[$0] == nil }.sorted()
        return (send, remove)
    }

    /// The record of what's indexed after `changes` were carried out.
    public static func indexed(after entries: [SpotlightEntry]) -> [String: Date] {
        Dictionary(entries.map { ($0.identifier, $0.updatedAt) }) { max($0, $1) }
    }
}
