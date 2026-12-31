//
//  SyncResolver.swift
//  Core
//
//  Phase 2, new in NorthTrace: the link and conflict rules sync needs, in one place. Helix had
//  no equivalent; it found notes by title throughout:
//  - `[[Title]]` links and backlinks matched the title text, so renaming a note broke every
//    link to it, and two notes with one title were ambiguous.
//  - The Welcome note was found by its title and its text rewritten on each update, so a note
//    someone titled "Welcome to Helix" was overwritten, and renaming the real one made Helix
//    recreate it.
//  - The Siri intent took the first note whose title matched exactly.
//  Here links carry the note's id; a typed title resolves to an id (or says it's ambiguous);
//  duplicate titles get an explicit, suggested repair; and an open note that changes on another
//  device follows one rule (decision 708A4429).
//

import Foundation

/// The link, title and conflict rules behind sync. Pure: tested without a database.
public nonisolated enum SyncResolver {

    // MARK: - Links by id

    /// The scheme of NorthTrace's in-app links (one form for every kind: `NavigationTarget`).
    public static let linkScheme = NavigationTarget.linkScheme

    /// The link to a note: `northtrace://note/<id>`. Renaming the note doesn't break it.
    public static func link(toNote id: UUID) -> URL? {
        NavigationTarget.note(id).url
    }

    /// The note a link points to, or `nil` when it isn't a NorthTrace note link.
    public static func noteID(from url: URL) -> UUID? {
        guard case .note(let id)? = NavigationTarget(url: url) else { return nil }
        return id
    }

    // MARK: - Titles

    /// What a typed `[[title]]` points to.
    public enum TitleMatch: Equatable, Sendable {
        case note(UUID)
        /// Several live notes share the title: the person picks one (oldest first).
        case ambiguous([UUID])
        case notFound
    }

    /// The form titles are compared in: trimmed, case- and accent-insensitive.
    public static func comparableTitle(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// Resolves a typed title to a note. Trashed notes and empty titles never match.
    public static func resolve(title: String, in notes: [Note]) -> TitleMatch {
        let wanted = comparableTitle(title)
        guard !wanted.isEmpty else { return .notFound }
        let matches = notes
            .filter { !$0.isInTrash && comparableTitle($0.title) == wanted }
            .sorted(by: oldestFirst)
        switch matches.count {
        case 0:  return .notFound
        case 1:  return .note(matches[0].id)
        default: return .ambiguous(matches.map(\.id))
        }
    }

    /// Groups of live notes that share a title, each oldest first. Empty titles don't count.
    public static func duplicateTitleGroups(in notes: [Note]) -> [[Note]] {
        Dictionary(grouping: notes.filter { !$0.isInTrash }, by: { comparableTitle($0.title) })
            .filter { !$0.key.isEmpty && $0.value.count > 1 }
            .values
            .map { $0.sorted(by: oldestFirst) }
            .sorted { comparableTitle($0[0].title) < comparableTitle($1[0].title) }
    }

    /// A suggested repair for one group: the oldest keeps its title, the others get the next
    /// free number ("Plan 2", "Plan 3"), skipping titles already in use. Nothing is renamed
    /// until the person accepts.
    public static func suggestedTitles(for group: [Note], allNotes: [Note]) -> [(id: UUID, title: String)] {
        guard let base = group.first?.title.trimmingCharacters(in: .whitespacesAndNewlines) else { return [] }
        var taken = Set(allNotes.filter { !$0.isInTrash }.map { comparableTitle($0.title) })
        var number = 2
        var renames: [(id: UUID, title: String)] = []
        for note in group.dropFirst() {
            var candidate = "\(base) \(number)"
            while taken.contains(comparableTitle(candidate)) {
                number += 1
                candidate = "\(base) \(number)"
            }
            taken.insert(comparableTitle(candidate))
            renames.append((note.id, candidate))
            number += 1
        }
        return renames
    }

    private static func oldestFirst(_ lhs: Note, _ rhs: Note) -> Bool {
        lhs.createdAt != rhs.createdAt ? lhs.createdAt < rhs.createdAt : lhs.id.uuidString < rhs.id.uuidString
    }

    // MARK: - An open note that changed on another device

    /// What an open editor loaded: the text's edit stamp at that moment.
    public struct EditBase: Equatable, Sendable {
        public let editedAt: Date?
        public let deviceID: String

        public init(editedAt: Date?, deviceID: String) {
            self.editedAt = editedAt
            self.deviceID = deviceID
        }

        public init(note: Note) {
            self.init(editedAt: note.contentEditedAt, deviceID: note.contentEditedByDeviceID)
        }
    }

    /// What the editor does when the note's text changes underneath it.
    public enum RemoteChange: Equatable, Sendable {
        /// Nothing to do: the text is what the editor loaded, or the change is this device's
        /// own save coming back from sync.
        case none
        /// Another device changed the text and nothing typed here is unsaved: show the new
        /// version.
        case showNewVersion
        /// Another device changed the text while edits here are unsaved: show the banner
        /// ("Show the new version" / "Keep mine", which saves the other version as a copy).
        case conflict(deviceName: String, editedAt: Date?)
    }

    public static func remoteChange(
        base: EditBase,
        note: Note,
        thisDevice: DeviceIdentity,
        hasUnsavedEdits: Bool
    ) -> RemoteChange {
        let current = EditBase(note: note)
        guard current != base else { return .none }
        guard current.deviceID != thisDevice.id else { return .none }
        guard hasUnsavedEdits else { return .showNewVersion }
        return .conflict(deviceName: note.contentEditedByDeviceName, editedAt: note.contentEditedAt)
    }

    /// The title of the copy "Keep mine" saves: the other device's version of the note.
    public static func conflictCopyTitle(of title: String, from deviceName: String) -> String {
        let device = deviceName.isEmpty ? String(localized: "another device", bundle: .module) : deviceName
        return String(localized: "\(title) (from \(device))", bundle: .module,
                      comment: "Title of the copy saved when a note changed on another device. First: note title; second: device name.")
    }
}

extension Note {

    /// "Keep mine": saves the version that arrived from another device as a copy (same type,
    /// folder, project and tags), then puts `mine` (with its words) back in this note. Returns
    /// the copy.
    @discardableResult
    public func keepMine(_ mine: String, plainText minePlainText: String, by device: DeviceIdentity, at date: Date = .now) -> Note {
        let copy = Note(title: SyncResolver.conflictCopyTitle(of: title, from: contentEditedByDeviceName), type: type)
        modelContext?.insert(copy)
        copy.edit(content: content, plainText: plainText,
                  by: DeviceIdentity(id: contentEditedByDeviceID, name: contentEditedByDeviceName), at: date)
        copy.file(in: folder)
        copy.assign(to: project)
        for tag in tags ?? [] { copy.addTag(tag) }
        edit(content: mine, plainText: minePlainText, by: device, at: date)
        return copy
    }
}
