//
//  Note.swift
//  Core
//
//  Ported from Helix 1 (Phase 2, file 14). Changes from Helix:
//  - The type is stored as its raw string (`typeRawValue`), so `#Predicate` can filter by it.
//    Helix stored the Codable enum, and its stored default (.update) disagreed with its init
//    default (.compose).
//  - Daily notes carry a `dailyKey` ("2026-11-15"). Helix found today's note by comparing the
//    title with a formatted date string, which breaks when the date format or language changes.
//  - One Trash: the shared `deletedAt`. Helix's own `isTrashed` / `trashedAt` are gone, and the
//    pin is no longer cleared on delete (lists skip the Trash, and Restore brings the pin back).
//  - Dropped `fileURL` / `saveMarkdown` (file-backed notes were never created anywhere) and
//    `markdownContent` (the rich-text codec arrives in Phase 5).
//  - The text changes only through `edit(content:plainText:by:at:)` (or `edit(markdown:by:at:)`),
//    which records the device and time (SyncResolver's conflict rule needs them; Helix had no
//    way to tell who edited a note).
//  - The words are stored beside the body (`plainText`, Phase 5 file 54), set by the same call,
//    so search filters in the store and cards and the connector never decode. Helix decoded
//    every note's RTF each time it searched or drew a card.
//  - `linkedTasks` arrived with UserTask (file 15) and `project` with Project (file 16);
//    `linkedPlans` arrived with BuildPlan (file 23).
//

import Foundation
import SwiftData

/// A note: rich text (Compose) or Markdown (Brainstorm, Note), with tags, a folder and
/// attached pictures or PDFs.
@Model
public nonisolated final class Note: SyncedRecord {
    public var id: UUID = UUID()
    public var title: String = ""
    /// The stored `NoteType`. Use `type`; this exists so queries can filter by type.
    public private(set) var typeRawValue: String = NoteType.defaultType.rawValue
    /// The body: `NoteBodyCodec`'s stored form for Compose notes, Markdown for the others.
    /// Change it with `edit`, which records who edited it (see SyncResolver).
    public private(set) var content: String = ""
    /// The body's words, without formatting or picture characters: for search, previews and
    /// the connector. Set together with `content` by `edit`, so the two never disagree.
    public private(set) var plainText: String = ""
    /// When the text was last edited, and on which device (`DeviceIdentity`). An open editor
    /// compares these with what it loaded to tell another device's edit from its own save.
    public private(set) var contentEditedAt: Date?
    public private(set) var contentEditedByDeviceID: String = ""
    public private(set) var contentEditedByDeviceName: String = ""
    /// A link the note came from (a captured or shared web page).
    public var sourceURL: String?
    public var isPinned: Bool = false
    /// Position in a manually ordered list.
    public var sortIndex: Int = 0
    /// Set on daily notes only: the day as `yyyy-MM-dd` (see `Note.dailyKey(for:)`).
    public private(set) var dailyKey: String?
    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now
    public var deletedAt: Date?

    /// The folder the note is filed in. Purging the folder leaves the note unfiled.
    public private(set) var folder: Folder?
    /// The project the note belongs to. Purging the project leaves the note without one.
    public private(set) var project: Project?
    @Relationship(inverse: \Tag.notes)
    public private(set) var tags: [Tag]? = []
    /// Pictures and PDFs; purged together with the note.
    @Relationship(deleteRule: .cascade, inverse: \NoteAttachment.note)
    public internal(set) var attachments: [NoteAttachment]? = []
    /// Tasks that link this note. Set through `UserTask.link(_:)` / `unlink(_:)`.
    public internal(set) var linkedTasks: [UserTask]? = []
    /// Build Plans that keep this note as supporting material. Set through `BuildPlan.link(_:)`.
    public internal(set) var linkedPlans: [BuildPlan]? = []

    public init(title: String, type: NoteType = .defaultType) {
        self.title = title
        self.typeRawValue = type.rawValue
    }

    /// The note's type. An unknown stored value (only possible from a newer app version)
    /// reads as the default. Change it with `changeType(to:)`, which keeps the body readable.
    public var type: NoteType {
        NoteType(rawValue: typeRawValue) ?? .defaultType
    }

    /// Sets the title the person typed. Unchanged text changes nothing, so typing that lands
    /// back on the same title doesn't touch the note (every touch redraws every note list).
    public func rename(to newTitle: String, at date: Date = .now) {
        guard newTitle != title else { return }
        title = newTitle
        touch(at: date)
    }

    // MARK: - Changing the type
    //
    // From Helix 1's NoteInspectorView Type picker (Phase 5, file 66). Helix's note screen
    // converted the body in an `.onChange` when the type changed, dropping all formatting and
    // pictures going to Markdown (it warned only about comments), and only while that note's
    // editor was on screen. Nothing converts a body between the two formats here yet (file 72
    // decides whether notes keep two formats), so the change is refused once the note has
    // anything in it.

    /// Whether the note can become `newType` now: always within one format, and between rich
    /// text and Markdown only while the note is empty (no words and no pictures or files).
    /// A daily note stays a `.note`.
    public func canChangeType(to newType: NoteType) -> Bool {
        guard newType != type else { return true }
        guard !isDailyNote else { return false }
        if newType.isMarkdown == type.isMarkdown { return true }
        return isEmptyBody
    }

    /// Makes the note `newType` when `canChangeType(to:)` allows it, and returns whether it
    /// did. Moving an empty note to the other format clears its stored body, so the other
    /// editor doesn't start from an empty envelope it can't read.
    @discardableResult
    public func changeType(to newType: NoteType, at date: Date = .now) -> Bool {
        guard newType != type else { return true }
        guard canChangeType(to: newType) else { return false }
        if newType.isMarkdown != type.isMarkdown {
            content = ""
            plainText = ""
        }
        typeRawValue = newType.rawValue
        touch(at: date)
        return true
    }

    /// No words and nothing attached. (A rich-text body's plain text leaves pictures out, so
    /// the attachments are checked too.)
    private var isEmptyBody: Bool {
        plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && liveAttachments.isEmpty
    }

    // MARK: - Text

    /// Replaces the note's body and its words, recording the device and time for conflict
    /// detection. Rich-text callers get both from the editor (`NoteBodyCodec.stored(_:)`).
    public func edit(content newContent: String, plainText newPlainText: String, by device: DeviceIdentity, at date: Date = .now) {
        guard newContent != content || newPlainText != plainText else { return }
        content = newContent
        plainText = newPlainText
        contentEditedAt = date
        contentEditedByDeviceID = device.id
        contentEditedByDeviceName = device.name
        touch(at: date)
    }

    /// Replaces a Markdown (or plain) body, which is its own plain text.
    public func edit(markdown: String, by device: DeviceIdentity, at date: Date = .now) {
        edit(content: markdown, plainText: markdown, by: device, at: date)
    }

    // MARK: - Daily notes

    /// Makes this the daily note for `day`. Daily notes are Markdown notes.
    public func makeDailyNote(for day: Date, calendar: Calendar = .current) {
        dailyKey = Note.dailyKey(for: day, calendar: calendar)
        typeRawValue = NoteType.note.rawValue
        touch()
    }

    public var isDailyNote: Bool { dailyKey != nil }

    /// The key for a day: `yyyy-MM-dd` in the given calendar's time zone, independent of the
    /// person's date format and language.
    public nonisolated static func dailyKey(for day: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    // MARK: - Relationships (both sides, one place)

    /// Files the note in `newFolder`, or leaves it unfiled with `nil`.
    public func file(in newFolder: Folder?) {
        folder?.notes?.removeAll { $0 === self }
        folder = newFolder
        if let newFolder, !(newFolder.notes ?? []).contains(where: { $0 === self }) {
            newFolder.notes.append(self)
        }
        touch()
    }

    /// Moves the note into `newProject`, or out of any project with `nil`.
    public func assign(to newProject: Project?) {
        project?.notes?.removeAll { $0 === self }
        project = newProject
        if let newProject, !(newProject.notes ?? []).contains(where: { $0 === self }) {
            newProject.notes.append(self)
        }
        touch()
    }

    public func addTag(_ tag: Tag) {
        guard !(tags ?? []).contains(where: { $0 === tag }) else { return }
        tags.append(tag)
        if !(tag.notes ?? []).contains(where: { $0 === self }) {
            tag.notes.append(self)
        }
        touch()
    }

    public func removeTag(_ tag: Tag) {
        tags?.removeAll { $0 === tag }
        tag.notes?.removeAll { $0 === self }
        touch()
    }

    /// Attaches a picture or file, moving it from any other note.
    public func attach(_ attachment: NoteAttachment) {
        guard !(attachments ?? []).contains(where: { $0 === attachment }) else { return }
        attachment.note?.attachments?.removeAll { $0 === attachment }
        // A capture's photo leaves the capture (whose pictures cascade) when it joins a note.
        attachment.capture?.pictures?.removeAll { $0 === attachment }
        attachment.capture = nil
        attachments.append(attachment)
        attachment.note = self
        touch()
    }

    /// Live tags (not in the Trash), by name.
    public var sortedTags: [Tag] {
        (tags ?? []).filter { !$0.isInTrash }.sorted { $0.name < $1.name }
    }
}
