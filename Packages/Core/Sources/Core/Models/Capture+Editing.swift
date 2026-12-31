//
//  Capture+Editing.swift
//  Core
//
//  Making and editing a capture on the iPhone or iPad (Phase 10b, file 113, from the Helix
//  Capture app's CaptureDraft and CaptureModel). Helix Capture saved to a Reminders list, with
//  the kind and photos as marker lines in the reminder's notes and the photos copied to iCloud
//  Drive; here a capture is a record with typed fields that syncs as it is. Captures are
//  edited where they were made, until they're sorted on the Mac.
//

import Foundation
import SwiftData
import UniformTypeIdentifiers

extension Capture {

    /// A new capture in `context`, with its words trimmed and only web links kept.
    @MainActor
    @discardableResult
    public static func make(text: String, kind: CaptureKind, links: [String] = [], deviceName: String,
                            in context: ModelContext, at date: Date = .now) -> Capture {
        let capture = Capture(text: text.trimmingCharacters(in: .whitespacesAndNewlines), kind: kind,
                              links: [], capturedAt: date, deviceName: deviceName)
        context.insert(capture)
        for link in links { capture.addLink(link, at: date) }
        return capture
    }

    /// Replaces the words. Unchanged text changes nothing.
    public func edit(text newText: String, at date: Date = .now) {
        guard newText != text else { return }
        text = newText
        touch(at: date)
    }

    // MARK: - Links

    /// A web link from what someone typed or pasted: `https://` is added when there's no
    /// scheme ("apple.com/notes"), and anything that isn't an http(s) address with a host is
    /// refused (`nil`).
    public nonisolated static func normalizedLink(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return nil }
        let candidate = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let url = URL(string: candidate), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host(), host.contains(".") else { return nil }
        return url.absoluteString
    }

    /// Adds a web link once. Returns `false` when it isn't a web link or is already there.
    @discardableResult
    public func addLink(_ raw: String, at date: Date = .now) -> Bool {
        guard let link = Self.normalizedLink(raw), !links.contains(link) else { return false }
        links.append(link)
        touch(at: date)
        return true
    }

    public func removeLink(_ link: String, at date: Date = .now) {
        guard links.contains(link) else { return }
        links.removeAll { $0 == link }
        touch(at: date)
    }

    // MARK: - Pictures

    /// The pictures still on it (a removed picture waits in the Trash until it's purged).
    public var livePictures: [NoteAttachment] {
        (pictures ?? []).filter { !$0.isInTrash }
    }

    /// Stores a chosen or taken photo on the capture, made smaller first (`PictureCompression`).
    @discardableResult
    public func addPicture(_ data: Data, type: UTType, at date: Date = .now) -> NoteAttachment {
        let prepared = PictureCompression.prepared(data, type: type)
        let fileExtension = prepared.type.preferredFilenameExtension ?? "jpg"
        let name = String(localized: "Picture", bundle: .module) + "." + fileExtension
        let picture = NoteAttachment(filename: name, mimeType: prepared.type.preferredMIMEType ?? "image/jpeg",
                                     data: prepared.data)
        addPicture(picture)
        touch(at: date)
        return picture
    }

    /// Takes a picture off: it goes to the Trash, like everything else, and sorting skips it.
    public func removePicture(_ picture: NoteAttachment, at date: Date = .now) {
        guard picture.capture === self, !picture.isInTrash else { return }
        picture.moveToTrash(at: date)
        touch(at: date)
    }

    /// Nothing worth keeping yet: no words, no links and no pictures.
    public nonisolated static func isEmpty(text: String, links: [String], pictureCount: Int) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && links.isEmpty && pictureCount == 0
    }
}
