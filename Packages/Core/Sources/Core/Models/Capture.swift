//
//  Capture.swift
//  Core
//
//  Phase 2, new in NorthTrace (Helix 1 had no Capture model). Helix stored captures as tasks
//  flagged `isJunkDrawer` (finding #47), and the iPhone sent the kind and the photos as marker
//  lines in the reminder's notes (`helix-capture-kind://idea`, `helix-capture-file://<name>`),
//  with the photos travelling separately through iCloud Drive. Here a capture is its own model
//  with typed fields: its kind, text, links and pictures sync with it. It waits in Capture until
//  it's sorted on the Mac (Capture+Sorting).
//

import Foundation
import SwiftData

/// What the person said a capture is when they captured it. Shown as a badge and used to
/// suggest how to sort it; nothing is sorted automatically.
public nonisolated enum CaptureKind: String, Codable, CaseIterable, Identifiable, Sendable {
    // Raw values are stored (and match Helix 1's, so the importer keeps them). Never rename them;
    // CaptureTests locks them.
    case idea
    case issue
    case inspiration
    case note

    public static let defaultKind = CaptureKind.note

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .idea:        String(localized: "Idea", bundle: .module)
        case .issue:       String(localized: "Issue", bundle: .module)
        case .inspiration: String(localized: "Inspiration", bundle: .module)
        case .note:        String(localized: "Note", bundle: .module)
        }
    }

    public var systemImage: String {
        switch self {
        case .idea:        "lightbulb"
        case .issue:       "ladybug"
        case .inspiration: "sparkles"
        case .note:        "note.text"
        }
    }
}

/// Something captured quickly (often on the iPhone) that waits to be sorted on the Mac into a
/// task, note, plan or issue.
@Model
public nonisolated final class Capture: SyncedRecord {
    public var id: UUID = UUID()
    /// What was typed or dictated. The first line becomes the title when it's sorted.
    public var text: String = ""
    /// The stored `CaptureKind`. Use `kind`; this exists so lists can filter by kind.
    public private(set) var kindRawValue: String = CaptureKind.defaultKind.rawValue
    /// Web links captured with it (shared pages, pasted URLs), in order.
    public var links: [String] = []
    /// When it was captured: the Capture list's sort order.
    public var capturedAt: Date = Date.now
    /// The device it was captured on (`DeviceIdentity.name`), for the row's detail.
    public var capturedOnDeviceName: String = ""
    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now
    public var deletedAt: Date?

    /// Photos captured with it. They move to the note made when it's sorted.
    @Relationship(deleteRule: .cascade, inverse: \NoteAttachment.capture)
    public internal(set) var pictures: [NoteAttachment]? = []

    public init(text: String, kind: CaptureKind = .defaultKind, links: [String] = [], capturedAt: Date = .now, deviceName: String = "") {
        self.text = text
        self.kindRawValue = kind.rawValue
        self.links = links
        self.capturedAt = capturedAt
        self.capturedOnDeviceName = deviceName
        self.createdAt = capturedAt
        self.updatedAt = capturedAt
    }

    public var kind: CaptureKind {
        get { CaptureKind(rawValue: kindRawValue) ?? .defaultKind }
        set {
            guard newValue != kind else { return }
            kindRawValue = newValue.rawValue
            touch()
        }
    }

    /// Adds a photo, moving it from any other capture or note.
    public func addPicture(_ picture: NoteAttachment) {
        guard !(pictures ?? []).contains(where: { $0 === picture }) else { return }
        picture.capture?.pictures?.removeAll { $0 === picture }
        picture.note?.attachments?.removeAll { $0 === picture }
        picture.note = nil
        modelContext?.insert(picture)
        picture.capture = self
        pictures.append(picture)
        touch()
    }

    // MARK: - Title and body

    /// The first non-empty line, trimmed: the title of whatever it's sorted into.
    public var titleLine: String {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
    }

    /// Everything after the title line, trimmed.
    public var body: String {
        var lines = text.components(separatedBy: .newlines)
        while let first = lines.first, first.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeFirst() }
        guard !lines.isEmpty else { return "" }
        lines.removeFirst()
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Live captures waiting to be sorted, newest first.
    public static func waiting(_ captures: [Capture]) -> [Capture] {
        captures.filter { !$0.isInTrash }.sorted { $0.capturedAt > $1.capturedAt }
    }
}
