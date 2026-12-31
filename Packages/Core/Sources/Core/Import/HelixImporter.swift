//
//  HelixImporter.swift
//  Core
//
//  Ported from Helix 1's HelixDocumentService.swift (Phase 3, file 36), import side only
//  (decision C30ACB09). Changes from Helix:
//  - Every item keeps its Helix id, and importing twice skips what's already here (counted as
//    skipped) instead of overwriting it, so edits made in NorthTrace since are safe.
//  - Old values are mapped once (`HelixValueMap`); data Helix kept inside text comes out once
//    (`HelixNoteText`): comments, picture markers, capture markers.
//  - Writes go through Core's own functions, so both sides of every link are set; the dates
//    Helix recorded are put back at the end (after the functions have touched the items).
//  - Capture tasks become `Capture` items; the Welcome note is left out; Helix's "Default"
//    profile fills NorthTrace's Default Constitution; Helix's Trash lands in NorthTrace's Trash
//    dated the import day.
//  - Helix's export, its prompt-template section and its own legacy handling are gone.
//  Split: notes and the plain records here, tasks and captures in +Tasks, Dev in +Dev.
//

import Foundation
import SwiftData

@MainActor
public final class HelixImporter {

    /// Turns a Compose note's RTF body (comments already split off) into NorthTrace's stored
    /// body (`NoteBodyCodec`). Supplied by the app, because RTF needs AppKit. Returns nil if
    /// the RTF can't be read; the note then keeps its words as plain text.
    public typealias RichTextConverter = (_ rtf: String, _ comments: [HelixNoteText.Comment]) -> (content: String, plainText: String)?

    /// What an import did, by kind of item ("Note", "Task", …).
    public struct Report: Equatable, Sendable {
        public var imported: [String: Int] = [:]
        /// Already here from an earlier import, so left as they are.
        public var skipped: [String: Int] = [:]
        /// Left out on purpose (the Welcome note), by kind.
        public var leftOut: [String: Int] = [:]
        /// Compose notes whose RTF couldn't be read; they came in as plain text.
        public var plainTextFallbacks = 0

        public var totalImported: Int { imported.values.reduce(0, +) }

        mutating func count(_ kind: String, imported wasImported: Bool) {
            if wasImported { imported[kind, default: 0] += 1 } else { skipped[kind, default: 0] += 1 }
        }
    }

    let context: ModelContext
    let device: DeviceIdentity
    let now: Date
    let convertRichText: RichTextConverter
    var report = Report()

    // Every item by its Helix id, whether imported now or already here.
    var projects: [UUID: Project] = [:]
    var folders: [UUID: Folder] = [:]
    var tags: [String: Tag] = [:]
    var constitutions: [UUID: Constitution] = [:]
    var notes: [UUID: Note] = [:]
    var tasks: [UUID: UserTask] = [:]
    var plans: [UUID: BuildPlan] = [:]
    var decisions: [UUID: Decision] = [:]
    var releases: [UUID: Release] = [:]
    /// The dates Helix recorded, put back on new items once every link is made.
    var dates: [(record: any SyncedRecord, created: Date, updated: Date)] = []

    /// - Parameters:
    ///   - device: recorded as the editor of every imported note's text.
    ///   - now: the import time; items from Helix's Trash are trashed at this time.
    public init(context: ModelContext, device: DeviceIdentity, now: Date = .now, convertRichText: @escaping RichTextConverter) {
        self.context = context
        self.device = device
        self.now = now
        self.convertRichText = convertRichText
    }

    /// Imports `archive` into the context (the caller saves). Safe to run again.
    @discardableResult
    public func run(_ archive: HelixArchive) -> Report {
        importTags(archive.tags ?? [])
        importProjects(archive.projects ?? [])
        importFolders(archive.folders ?? [])
        importProfiles(archive.projectProfiles ?? [])
        importNotes(archive.notes ?? [])
        importAttachments(archive.attachments ?? [])
        importTasks(archive.tasks ?? [], photos: archive.capturePhotos ?? [])
        importPlans(archive.buildPlans ?? [])
        importDevTasks(archive.devTasks ?? [])
        importDecisions(archive.decisions ?? [])
        importReleases(archive.releases ?? [])
        importIssues(archive.issueLogs ?? [])
        for entry in dates {
            entry.record.createdAt = entry.created
            entry.record.updatedAt = entry.updated
        }
        return report
    }

    // MARK: - Helpers

    /// Every existing item of a kind by id (Trash included).
    func existing<T: PersistentModel & SyncedRecord>(_ type: T.Type) -> [UUID: T] {
        let all = (try? context.fetch(FetchDescriptor<T>())) ?? []
        return Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Helix's Trash lands in NorthTrace's Trash, dated now, so the full 7 days apply.
    func trashIfNeeded(_ record: any SyncedRecord, isTrashed: Bool) {
        if isTrashed { record.moveToTrash(at: now) }
    }

    // MARK: - Tags, projects, folders, profiles

    func importTags(_ payloads: [HelixArchive.Tag]) {
        let all = (try? context.fetch(FetchDescriptor<Tag>())) ?? []
        for tag in all where !tag.isInTrash { tags[tag.name] = tags[tag.name] ?? tag }
        for payload in payloads {
            // Tag names are stored normalized (trimmed, lower-cased), so that's the key.
            let key = Tag.normalizedName(payload.name)
            guard tags[key] == nil else { report.count("Tag", imported: false); continue }
            let tag = Tag(name: payload.name)
            _ = tag.setColor(hex: payload.colorHex)
            context.insert(tag)
            tags[key] = tag
            report.count("Tag", imported: true)
        }
    }

    func importProjects(_ payloads: [HelixArchive.Project]) {
        projects = existing(Project.self)
        for payload in payloads {
            guard projects[payload.id] == nil else { report.count("Project", imported: false); continue }
            let project = Project(title: payload.projectTitle, subtitle: payload.subtitle, phase: payload.phase, targetDate: payload.targetDate)
            project.id = payload.id
            project.isArchived = payload.isArchived
            project.sortOrder = payload.sortOrder
            _ = project.setColor(hex: payload.colorHex)
            context.insert(project)
            projects[payload.id] = project
            dates.append((project, payload.createdAt, payload.updatedAt))
            report.count("Project", imported: true)
        }
    }

    func importFolders(_ payloads: [HelixArchive.Folder]) {
        folders = existing(Folder.self)
        var created: [HelixArchive.Folder] = []
        for payload in payloads {
            guard folders[payload.id] == nil else { report.count("Folder", imported: false); continue }
            let folder = Folder(name: payload.name)
            folder.id = payload.id
            folder.isArchived = payload.isArchived
            folder.sortOrder = payload.sortOrder
            _ = folder.setColor(hex: payload.colorHex)
            context.insert(folder)
            folders[payload.id] = folder
            created.append(payload)
            // Helix folders had no edit date; the creation date stands in.
            dates.append((folder, payload.createdAt, payload.createdAt))
            report.count("Folder", imported: true)
        }
        // Parents once every folder exists; `move(to:)` refuses a loop.
        for payload in created {
            guard let folder = folders[payload.id] else { continue }
            if let parent = payload.parentFolderID.flatMap({ folders[$0] }) { _ = folder.move(to: parent) }
            if let project = payload.projectID.flatMap({ projects[$0] }) { folder.assign(to: project) }
        }
    }

    func importProfiles(_ payloads: [HelixArchive.Profile]) {
        constitutions = existing(Constitution.self)
        for payload in payloads {
            // Helix found its Default by name (Gains #58); it fills NorthTrace's Default instead
            // of becoming a second one.
            if payload.name == "Default", let target = try? Constitution.ensureDefault(in: context) {
                fillEmpty(target, from: payload)
                constitutions[payload.id] = target
                report.count("Constitution", imported: true)
                continue
            }
            guard constitutions[payload.id] == nil else { report.count("Constitution", imported: false); continue }
            let constitution = Constitution(name: payload.name, id: payload.id)
            context.insert(constitution)
            fillEmpty(constitution, from: payload)
            constitutions[payload.id] = constitution
            dates.append((constitution, payload.createdAt, payload.updatedAt))
            report.count("Constitution", imported: true)
        }
        let shared = payloads.first(where: \.isShared).flatMap { constitutions[$0.id] }
        if let shared {
            let all = (try? context.fetch(FetchDescriptor<Constitution>())) ?? []
            Constitution.markShared(shared, among: all)
        }
    }

    /// Fills the constitution's empty sections from Helix's profile; never overwrites text.
    private func fillEmpty(_ constitution: Constitution, from payload: HelixArchive.Profile) {
        if constitution.techStack.isEmpty { constitution.techStack = payload.techStack }
        if constitution.conventions.isEmpty { constitution.conventions = payload.conventions }
        if constitution.preferredPatterns.isEmpty { constitution.preferredPatterns = payload.preferredPatterns }
        if constitution.constraints.isEmpty { constitution.constraints = payload.constraints }
        if constitution.iconName == nil { constitution.iconName = payload.iconName }
        if constitution.colorHex == nil { _ = constitution.setColor(hex: payload.colorHex) }
    }

    // MARK: - Notes

    func importNotes(_ payloads: [HelixArchive.Note]) {
        notes = existing(Note.self)
        for payload in payloads {
            if payload.isWelcomeNote == true {
                report.leftOut["Note", default: 0] += 1
                continue
            }
            guard notes[payload.id] == nil else { report.count("Note", imported: false); continue }
            let note = Note(title: payload.noteTitle, type: HelixValueMap.noteType(payload.noteType))
            note.id = payload.id
            context.insert(note)
            let body = body(of: payload)
            note.edit(content: body.content, plainText: body.plainText, by: device, at: payload.updatedAt)
            note.sourceURL = payload.sourceURL
            note.isPinned = payload.isPinned
            note.sortIndex = payload.sortIndex
            if let key = payload.dailyDate, let day = HelixValueMap.day(fromDailyKey: key) {
                note.makeDailyNote(for: day)
            }
            if let folder = payload.folderID.flatMap({ folders[$0] }) { note.file(in: folder) }
            if let project = payload.projectID.flatMap({ projects[$0] }) { note.assign(to: project) }
            for name in payload.tagNames {
                if let tag = tags[Tag.normalizedName(name)] { note.addTag(tag) }
            }
            trashIfNeeded(note, isTrashed: payload.isTrashed)
            notes[payload.id] = note
            dates.append((note, payload.createdAt, payload.updatedAt))
            report.count("Note", imported: true)
        }
    }

    /// The note's text in NorthTrace's form, with its words.
    private func body(of payload: HelixArchive.Note) -> (content: String, plainText: String) {
        guard HelixValueMap.isRichText(noteType: payload.noteType) else {
            let markdown = HelixNoteText.markdown(from: payload.content)
            return (markdown, markdown)
        }
        let (rtf, comments) = HelixNoteText.splitComments(payload.content)
        guard rtf.hasPrefix("{\\rtf") else { return (rtf, rtf) }   // a Compose note that was never formatted
        if let converted = convertRichText(rtf, comments) { return converted }
        report.plainTextFallbacks += 1
        return (rtf, rtf)
    }
}
