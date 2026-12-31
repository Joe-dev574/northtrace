//
//  SpotlightIndexer.swift
//  Core
//
//  Ported from Helix 1's Services/SpotlightService.swift and the indexing in
//  SpotlightIndexingRoot (Phase 10d): keeps the system's Spotlight search in step with the
//  library, so notes, tasks and projects can be found from ⌘Space. Core's `SpotlightPlan`
//  (tested) decides what to send and what to remove; this writes it to Core Spotlight.
//  Changes from Helix:
//  - One pass a second after saves settle, over the whole library, sending only what changed
//    since the record kept between launches; Helix re-sent everything at every launch and
//    watched two queries in a view.
//  - The record is kept per Mac (Spotlight's index is per Mac); turning note text on or off
//    sends every note again.
//  - Never in tests or an in-memory store.
//  - Shared by the Mac and the iPhone and iPad (Spotlight's index is per device), so it lives
//    in Core (moved from the Mac target with the phone's Spotlight).
//  A clicked result is the app's job: the Mac's app delegate (SpotlightHandoff.swift), the
//  phone's PhoneRootView.
//

import CoreSpotlight
import Design
import Foundation
import OSLog
import SwiftData

@MainActor
public final class SpotlightIndexer {

    /// Whether Spotlight gets a note's words (Settings ▸ iCloud & Data). Off by default, as in
    /// Helix: titles, projects and tags are found either way.
    public static let includesNoteTextKey = "spotlight.includesNoteText"
    /// What's indexed: identifier → the change it was indexed at (seconds since 2001).
    private static let indexedKey = "spotlight.indexed"
    /// The note-text choice the record was made with.
    private static let indexedWithTextKey = "spotlight.indexedWithNoteText"

    private var context: ModelContext?
    private var observers: [NSObjectProtocol] = []
    private var scheduled: Task<Void, Never>?

    /// Starts keeping Spotlight in step. Once per launch; never in tests or an in-memory store.
    public init() {}

    public func start(in context: ModelContext) {
        guard self.context == nil else { return }
        let launch = NorthTraceStore.LaunchContext.current()
        guard !launch.isUnitTestHost, !launch.inMemoryRequested, CSSearchableIndex.isIndexingAvailable() else { return }
        self.context = context
        // After saves, and after a settings change (the note-text switch); a pass with nothing
        // to do costs one fetch.
        let watched: [(Notification.Name, AnyObject?)] = [
            (ModelContext.didSave, context),
            (UserDefaults.didChangeNotification, nil),
        ]
        observers = watched.map { name, object in
            NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.schedule() }
            }
        }
        schedule()
    }

    /// Runs a pass a second after the last of a burst of saves (typing saves often).
    public func schedule() {
        scheduled?.cancel()
        scheduled = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await self?.pass()
        }
    }

    private func pass() async {
        guard let context else { return }
        let defaults = UserDefaults.standard
        let includesText = defaults.bool(forKey: Self.includesNoteTextKey)
        var indexed = (defaults.dictionary(forKey: Self.indexedKey) as? [String: Double] ?? [:])
            .mapValues(Date.init(timeIntervalSinceReferenceDate:))
        // A different note-text choice: every note goes again.
        if defaults.bool(forKey: Self.indexedWithTextKey) != includesText {
            indexed = indexed.filter { !$0.key.contains("://note/") }
        }

        let notes = (try? context.fetch(FetchDescriptor<Note>(predicate: #Predicate { $0.deletedAt == nil }))) ?? []
        let tasks = (try? context.fetch(FetchDescriptor<UserTask>(predicate: #Predicate { $0.deletedAt == nil }))) ?? []
        let projects = (try? context.fetch(FetchDescriptor<Project>(predicate: #Predicate { $0.deletedAt == nil }))) ?? []
        let entries = SpotlightPlan.entries(notes: notes, tasks: tasks, projects: projects, includesNoteText: includesText)
        let (send, remove) = SpotlightPlan.changes(entries: entries, indexed: indexed)
        guard !send.isEmpty || !remove.isEmpty else { return }

        let index = CSSearchableIndex.default()
        do {
            if !send.isEmpty { try await index.indexSearchableItems(send.map(Self.item(for:))) }
            if !remove.isEmpty { try await index.deleteSearchableItems(withIdentifiers: remove) }
        } catch {
            AppLog.app.error("Updating Spotlight failed: \(error.localizedDescription)")
            return
        }
        defaults.set(SpotlightPlan.indexed(after: entries).mapValues(\.timeIntervalSinceReferenceDate), forKey: Self.indexedKey)
        defaults.set(includesText, forKey: Self.indexedWithTextKey)
        AppLog.app.info("Spotlight: \(send.count, privacy: .public) sent, \(remove.count, privacy: .public) removed")
    }

    /// The Spotlight item for an entry; its identifier is the item's link.
    private static func item(for entry: SpotlightEntry) -> CSSearchableItem {
        let attributes = CSSearchableItemAttributeSet(contentType: .text)
        attributes.title = entry.title.isEmpty ? untitled(entry.kind) : entry.title
        attributes.contentDescription = [entry.projectName, entry.details.isEmpty ? nil : entry.details]
            .compactMap { $0 }.joined(separator: " · ")
        attributes.keywords = entry.keywords
        attributes.dueDate = entry.dueDate
        attributes.contentModificationDate = entry.updatedAt
        return CSSearchableItem(uniqueIdentifier: entry.identifier, domainIdentifier: domain(entry.kind),
                                attributeSet: attributes)
    }

    private static func untitled(_ kind: SpotlightEntry.Kind) -> String {
        switch kind {
        case .note: String(localized: "Untitled Note", bundle: .module)
        case .task: String(localized: "Untitled Task", bundle: .module)
        case .project: String(localized: "Untitled Project", bundle: .module)
        }
    }

    private static func domain(_ kind: SpotlightEntry.Kind) -> String {
        switch kind {
        case .note: "com.tnt.northTrace.note"
        case .task: "com.tnt.northTrace.task"
        case .project: "com.tnt.northTrace.project"
        }
    }
}
