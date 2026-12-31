//
//  HelixImporter+Tasks.swift
//  Core
//
//  Phase 3: note pictures, tasks and Helix Capture items (see HelixImporter). Helix kept a
//  capture as a task with the `isJunkDrawer` flag and its kind and photos as marker lines
//  (Gains #47, #126); here each becomes a `Capture` with a typed kind and its photos as
//  pictures. A capture that was already done in Helix goes to the Trash, like a sorted one.
//

import CryptoKit
import Foundation
import SwiftData

extension HelixImporter {

    // MARK: - Note pictures

    func importAttachments(_ payloads: [HelixArchive.Attachment]) {
        let present = existing(NoteAttachment.self)
        for payload in payloads {
            guard present[payload.id] == nil else { report.count("Picture", imported: false); continue }
            let picture = NoteAttachment(filename: payload.filename, mimeType: payload.mimeType, data: payload.data)
            picture.id = payload.id
            context.insert(picture)
            if let note = payload.noteID.flatMap({ notes[$0] }) { note.attach(picture) }
            dates.append((picture, payload.createdAt, payload.createdAt))
            report.count("Picture", imported: true)
        }
    }

    // MARK: - Tasks and captures

    func importTasks(_ payloads: [HelixArchive.Task], photos: [HelixArchive.CapturePhoto]) {
        tasks = existing(UserTask.self)
        let captures = existing(Capture.self)
        let photosByTask = Dictionary(grouping: photos, by: \.taskID)
        for payload in payloads {
            if payload.isJunkDrawer {
                guard captures[payload.id] == nil else { report.count("Capture", imported: false); continue }
                importCapture(payload, photos: photosByTask[payload.id] ?? [])
                continue
            }
            guard tasks[payload.id] == nil else { report.count("Task", imported: false); continue }
            let task = UserTask(title: payload.taskTitle, dueDate: payload.dueDate, priority: HelixValueMap.priority(payload.priority))
            task.id = payload.id
            context.insert(task)
            task.details = payload.notes
            task.isFlagged = payload.isFlagged
            task.sortIndex = payload.sortIndex
            if payload.isCompleted { task.complete(at: payload.completedAt ?? payload.updatedAt) }
            if let folder = payload.folderID.flatMap({ folders[$0] }) { task.file(in: folder) }
            if let project = payload.projectID.flatMap({ projects[$0] }) { task.assign(to: project) }
            for name in payload.tagNames {
                if let tag = tags[Tag.normalizedName(name)] { task.addTag(tag) }
            }
            for noteID in payload.linkedNoteIDs {
                if let note = notes[noteID] { task.link(note) }
            }
            trashIfNeeded(task, isTrashed: payload.isTrashed)
            tasks[payload.id] = task
            dates.append((task, payload.createdAt, payload.updatedAt))
            report.count("Task", imported: true)
        }
    }

    private func importCapture(_ payload: HelixArchive.Task, photos: [HelixArchive.CapturePhoto]) {
        let capture = Capture(
            text: HelixNoteText.captureText(title: payload.taskTitle, notes: payload.notes),
            kind: HelixValueMap.captureKind(payload.captureKind),
            capturedAt: payload.createdAt,
            deviceName: "Helix"
        )
        capture.id = payload.id
        context.insert(capture)
        for photo in photos {
            let picture = NoteAttachment(filename: photo.name, mimeType: photo.mimeType, data: photo.data)
            picture.id = Self.pictureID(task: photo.taskID, name: photo.name)
            capture.addPicture(picture)
            dates.append((picture, payload.createdAt, payload.createdAt))
        }
        // Done in Helix means sorted; sorted captures live in the Trash in NorthTrace.
        trashIfNeeded(capture, isTrashed: payload.isTrashed || payload.isCompleted)
        dates.append((capture, payload.createdAt, payload.updatedAt))
        report.count("Capture", imported: true)
    }

    /// A capture photo's id. Helix gave the photos none, so it's made from the capture's id
    /// and the file name: the same photo gets the same id on every import and every device.
    nonisolated static func pictureID(task: UUID, name: String) -> UUID {
        let digest = SHA256.hash(data: Data("\(task.uuidString)/\(name)".utf8))
        var bytes = Array(digest.prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50   // version 5 style: name-based
        bytes[8] = (bytes[8] & 0x3F) | 0x80   // RFC 4122 variant
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}
