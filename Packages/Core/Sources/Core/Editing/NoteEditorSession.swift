//
//  NoteEditorSession.swift
//  Core
//
//  Ported from Helix 1's NoteEditorModel.swift (Phase 5, file 63): what happens to a note while
//  it's open in an editor: saving, pictures taken out of the text, and changes made elsewhere.
//  The screen tells it what the editor holds (the stored body, its words, the pictures it shows,
//  worked out by NoteBodyCodec in Editor); this decides when and what to save. Changes from
//  Helix:
//  - Only pictures the person took out of the text here go to the Trash, and a picture whose
//    anchor comes back (Undo) is restored. Helix deleted, for good, every picture on the note
//    that wasn't a marker in the text: every picture of a Markdown note (whose pictures aren't
//    markers), every picture on the attachment shelf, and pictures just added on another device
//    whenever this device saved older text.
//  - Saving goes through `Note.edit(content:plainText:by:at:)` (the device stamp SyncResolver
//    needs); Helix set `content` and `updatedAt` by hand.
//  - Changes from another device follow `SyncResolver.remoteChange` (decision 708A4429): the new
//    version shows quietly when nothing here is unsaved, otherwise the conflict banner offers
//    Show the new version / Keep mine. Helix only watched for the connector, and reloaded over
//    the person's typing.
//  - A failed save is a fact (`saveFailed`) the screen words; Helix built an English message.
//  - Dropped: `isSaving` (set and cleared in the same moment, so never seen), the legacy
//    note-type migration, and the file-backed Markdown save (no such notes).
//

import Foundation
import Observation
import SwiftData

@MainActor @Observable
public final class NoteEditorSession {

    /// What the editor holds: the body to store, its words, and the pictures its text shows.
    public struct Draft: Equatable, Sendable {
        public var content: String
        public var plainText: String
        public var pictureIDs: Set<UUID>

        public init(content: String, plainText: String, pictureIDs: Set<UUID>) {
            self.content = content
            self.plainText = plainText
            self.pictureIDs = pictureIDs
        }
    }

    public let noteID: UUID
    /// Set when the note changed on another device while edits here were unsaved: the screen
    /// shows the banner and calls `showNewVersion()` or `keepMine()`.
    public private(set) var conflict: (deviceName: String, editedAt: Date?)?
    /// The last save failed (the store refused it). The screen says so and offers to try again.
    public private(set) var saveFailed = false

    @ObservationIgnored private let note: Note
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let device: DeviceIdentity
    @ObservationIgnored private let saveDelay: Duration
    @ObservationIgnored private var base: SyncResolver.EditBase
    @ObservationIgnored private var pending: Draft?
    @ObservationIgnored private var shownPictures: Set<UUID>
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    /// When true, saving sets the note's title from its first line (as in Apple Notes).
    @ObservationIgnored public var titleFollowsFirstLine = false

    /// - Parameters:
    ///   - shownPictures: the pictures the text shows as the editor opens it.
    public init(note: Note, context: ModelContext, device: DeviceIdentity, shownPictures: Set<UUID>,
                saveDelay: Duration = .milliseconds(1500)) {
        self.note = note
        self.context = context
        self.device = device
        self.saveDelay = saveDelay
        noteID = note.id
        base = SyncResolver.EditBase(note: note)
        self.shownPictures = shownPictures
        Self.openSessions.removeAll { $0.session == nil }
        Self.openSessions.append(WeakSession(session: self))
    }

    public var hasUnsavedEdits: Bool { pending != nil }

    // MARK: - Open editors

    private struct WeakSession {
        weak var session: NoteEditorSession?
    }

    /// Every session still open, in any window. Weak, so a closed editor drops out by itself.
    private static var openSessions: [WeakSession] = []

    /// Saves what's typed but not yet saved in every open editor of the note, so something
    /// about to read the note (sharing, printing, the connector in Phase 9) sees the latest
    /// words rather than the last save after a pause.
    public static func saveOpenEdits(of noteID: UUID) {
        openSessions.removeAll { $0.session == nil }
        for entry in openSessions where entry.session?.noteID == noteID {
            entry.session?.save()
        }
    }

    /// Saves every open editor of every note: for readers that look across all notes at once
    /// (the connector's search and Today, Phase 9 file 102).
    public static func saveAllOpenEdits() {
        openSessions.removeAll { $0.session == nil }
        for entry in openSessions { entry.session?.save() }
    }

    // MARK: - Saving

    /// The editor's text changed: it's saved after a short pause in typing.
    public func textChanged(_ draft: Draft) {
        pending = draft
        saveTask?.cancel()
        saveTask = Task { [weak self, saveDelay] in
            try? await Task.sleep(for: saveDelay)
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    /// Saves now: when the note closes, the window goes, the app goes to the background, or
    /// before something else changes the note (the connector's handshake, Phase 9).
    public func save(at date: Date = .now) {
        saveTask?.cancel()
        saveTask = nil
        guard let draft = pending, note.isLive, !note.isInTrash, conflict == nil else { return }
        note.edit(content: draft.content, plainText: draft.plainText, by: device, at: date)
        if titleFollowsFirstLine { note.title = NoteTitle.fromFirstLine(of: draft.plainText) }
        updatePictures(shown: draft.pictureIDs, at: date)
        pending = nil
        base = SyncResolver.EditBase(note: note)
        do {
            try context.save()
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }

    /// Pictures taken out of the text here go to the Trash; a picture whose anchor is back
    /// (Undo) is restored. Pictures the text never showed are left alone.
    private func updatePictures(shown: Set<UUID>, at date: Date) {
        let attachments = note.attachments ?? []
        for picture in attachments where shownPictures.contains(picture.id) && !shown.contains(picture.id) && !picture.isInTrash {
            picture.moveToTrash(at: date)
        }
        for picture in attachments where shown.contains(picture.id) && picture.isInTrash {
            picture.restore(at: date)
        }
        shownPictures = shown
    }

    // MARK: - Changes made elsewhere

    /// The note's text changed underneath the editor (sync brought another device's edit).
    /// Returns what the editor does: `.showNewVersion` means reload from the note; `.conflict`
    /// also sets `conflict` for the banner; `.none` means the change was this editor's own.
    @discardableResult
    public func noteChangedElsewhere() -> SyncResolver.RemoteChange {
        var change = SyncResolver.remoteChange(base: base, note: note, thisDevice: device, hasUnsavedEdits: hasUnsavedEdits)
        // The rule reads an edit stamped with this device as this editor's own save coming back.
        // This session moves its base on every save, so a same-device edit that differs from the
        // base came from another editor here: the same note open in a second window (file 69).
        if change == .none, SyncResolver.EditBase(note: note) != base {
            change = hasUnsavedEdits ? .conflict(deviceName: device.name, editedAt: note.contentEditedAt) : .showNewVersion
        }
        switch change {
        case .none:
            break
        case .showNewVersion:
            base = SyncResolver.EditBase(note: note)
        case .conflict(let deviceName, let editedAt):
            saveTask?.cancel()
            conflict = (deviceName, editedAt)
        }
        return change
    }

    /// Banner: drop what's unsaved here and show the other device's version (reload the editor
    /// from the note).
    public func showNewVersion() {
        pending = nil
        conflict = nil
        base = SyncResolver.EditBase(note: note)
    }

    /// Banner: keep the text typed here; the other device's version is saved as a copy.
    /// Returns the copy.
    @discardableResult
    public func keepMine(at date: Date = .now) -> Note? {
        guard let draft = pending else {
            conflict = nil
            return nil
        }
        let copy = note.keepMine(draft.content, plainText: draft.plainText, by: device, at: date)
        updatePictures(shown: draft.pictureIDs, at: date)
        pending = nil
        conflict = nil
        base = SyncResolver.EditBase(note: note)
        saveFailed = (try? context.save()) == nil
        return copy
    }
}

/// A note's title from its text, for notes whose title follows their first line.
public nonisolated enum NoteTitle {

    /// The first line with words, without Markdown heading marks, at most `limit` characters.
    public static func fromFirstLine(of plainText: String, limit: Int = 120) -> String {
        let line = plainText.split(whereSeparator: \.isNewline)
            .lazy.map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
        let words = line.replacing(/^#{1,6}\s+/, with: "")
        return words.count > limit ? String(words.prefix(limit)) : words
    }
}
