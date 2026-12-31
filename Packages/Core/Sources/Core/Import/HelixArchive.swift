//
//  HelixArchive.swift
//  Core
//
//  Ported from Helix 1's HelixDocument.swift (Phase 3, file 35) as the read-only import
//  contract: the `.helix` archive Helix 1 writes (v1, and v2 with pictures). Changes from Helix:
//  - Decoding only. NorthTrace never writes this format.
//  - Every section and every field added after v1 is optional, so both versions read.
//  - Helix's v1 export (and its own importer) lived in the same type; the importer here is
//    `HelixImporter`, and the old values are mapped once in `HelixValueMap`.
//  Field names match the JSON keys exactly; never rename them.
//

import Foundation

/// A `.helix` archive, as Helix 1 writes it.
public nonisolated struct HelixArchive: Decodable, Sendable {
    /// The newest archive version this importer understands.
    public static let supportedVersion = 2

    public let version: Int
    public let metadata: Metadata
    public var notes: [Note]?
    public var tasks: [Task]?
    public var projects: [Project]?
    public var folders: [Folder]?
    public var tags: [Tag]?
    public var projectProfiles: [Profile]?
    public var buildPlans: [Plan]?
    public var devTasks: [DevTask]?
    public var decisions: [Decision]?
    public var issueLogs: [Issue]?
    public var releases: [Release]?
    /// v2: note pictures and files.
    public var attachments: [Attachment]?
    /// v2: Helix Capture photos.
    public var capturePhotos: [CapturePhoto]?

    public struct Metadata: Decodable, Sendable {
        public let appName: String
        public let appVersion: String
        public let exportedAt: Date
        public let deviceName: String?
    }

    public struct Note: Decodable, Sendable {
        public let id: UUID
        public let noteTitle: String
        /// RTF for Compose (and Meeting) notes, Markdown for the others. Either may end with a
        /// `HELIX_COMMENTS:` JSON block and contain `[helix-image:…]` picture markers.
        public let content: String
        public let noteType: String
        public let sourceURL: String?
        public let isPinned: Bool
        public let isTrashed: Bool
        public let trashedAt: Date?
        public let sortIndex: Int
        public let createdAt: Date
        public let updatedAt: Date
        public let folderID: UUID?
        public let projectID: UUID?
        public let tagNames: [String]
        public let dailyDate: String?
        public let isWelcomeNote: Bool?
    }

    public struct Task: Decodable, Sendable {
        public let id: UUID
        public let taskTitle: String
        public let notes: String?
        public let dueDate: Date?
        public let priority: Int
        public let isCompleted: Bool
        public let isFlagged: Bool
        /// A Helix Capture item, still waiting to be sorted.
        public let isJunkDrawer: Bool
        public let isTrashed: Bool
        public let trashedAt: Date?
        public let completedAt: Date?
        public let createdAt: Date
        public let updatedAt: Date
        public let sortIndex: Int
        public let folderID: UUID?
        public let projectID: UUID?
        public let tagNames: [String]
        public let linkedNoteIDs: [UUID]
        public let captureKind: String?
    }

    public struct Project: Decodable, Sendable {
        public let id: UUID
        public let projectTitle: String
        public let subtitle: String?
        public let phase: String?
        public let targetDate: Date?
        public let isArchived: Bool
        public let colorHex: String?
        public let sortOrder: Int
        public let createdAt: Date
        public let updatedAt: Date
    }

    public struct Folder: Decodable, Sendable {
        public let id: UUID
        public let name: String
        public let colorHex: String?
        public let isArchived: Bool
        public let sortOrder: Int
        public let createdAt: Date
        public let parentFolderID: UUID?
        public let projectID: UUID?
    }

    /// Helix tags have no id: the name is their identity.
    public struct Tag: Decodable, Sendable {
        public let name: String
        public let colorHex: String?
    }

    /// A Helix project profile: a NorthTrace Constitution.
    public struct Profile: Decodable, Sendable {
        public let id: UUID
        public let name: String
        public let isShared: Bool
        public let iconName: String?
        public let colorHex: String?
        public let techStack: String
        public let conventions: String
        public let preferredPatterns: String
        public let constraints: String
        public let createdAt: Date
        public let updatedAt: Date
    }

    public struct Plan: Decodable, Sendable {
        public let id: UUID
        public let title: String
        public let whatBuilding: String
        public let whyBuilding: String
        public let openQuestions: String
        public let doneCriteria: String
        public let risks: String?
        public let context: String
        public let statusRaw: String
        public let createdAt: Date
        public let updatedAt: Date
        public let shippedAt: Date?
        public let targetShipDate: Date?
        public let commitHash: String?
        public let prURL: String?
        public let externalTicketURL: String?
        public let learnings: String?
        public let parentPlanID: UUID?
        public let profileID: UUID?
        public let projectID: UUID?
        public let relatedNoteIDs: [UUID]?
    }

    public struct DevTask: Decodable, Sendable {
        public let id: UUID
        public let title: String
        public let notes: String?
        public let isCompleted: Bool
        public let isTechDebt: Bool
        public let completedAt: Date?
        public let createdAt: Date
        public let promotedUserTaskID: UUID?
        public let buildPlanID: UUID?
        public let hardeningKey: String?
    }

    public struct Decision: Decodable, Sendable {
        public let id: UUID
        public let title: String
        public let rationale: String
        public let alternatives: String?
        public let statusRaw: String
        public let decidedAt: Date
        public let linkedPlanID: UUID?
    }

    public struct Issue: Decodable, Sendable {
        public let id: UUID
        public let title: String
        public let notes: String
        public let resolution: String?
        public let statusRaw: String
        public let isTechDebt: Bool
        public let severityRaw: Int
        public let createdAt: Date
        public let resolvedAt: Date?
        public let linkedPlanID: UUID?
        public let decisionID: UUID?
        public let projectID: UUID?
        public let releaseID: UUID?
    }

    public struct Release: Decodable, Sendable {
        public let id: UUID
        public let version: String
        public let buildNumber: String
        public let kindRaw: String
        public let stageRaw: String
        public let targetDate: Date?
        public let releasedAt: Date?
        public let whatsNew: String
        public let internalNotes: String
        public let createdAt: Date
        public let updatedAt: Date
        public let projectID: UUID?
        public let planIDs: [UUID]
        public let checklist: [ChecklistItem]
        public let submissions: [Submission]?
    }

    public struct Submission: Decodable, Sendable {
        public let id: UUID
        public let submittedAt: Date
        public let buildNumber: String
        public let outcomeRaw: String
        public let guidelines: String
        public let appleMessage: String
        public let resolution: String
        public let resolvedAt: Date?
        public let decidedAt: Date?
    }

    public struct ChecklistItem: Decodable, Sendable {
        public let id: UUID
        public let title: String
        public let isDone: Bool
        public let sortIndex: Int
    }

    /// v2: a note's picture or file. The id is the UUID in the note's `[helix-image:…]` marker.
    public struct Attachment: Decodable, Sendable {
        public let id: UUID
        public let filename: String
        public let mimeType: String
        public let createdAt: Date
        public let noteID: UUID?
        public let data: Data
    }

    /// v2: a Helix Capture photo, owned by the capture task whose notes name it.
    public struct CapturePhoto: Decodable, Sendable {
        public let taskID: UUID
        public let name: String
        public let mimeType: String
        public let data: Data
    }

    // MARK: - Reading

    public enum ReadError: Error, Equatable {
        /// The file isn't a `.helix` archive (or is damaged).
        case unreadable(String)
        /// Written by a newer Helix than this importer understands.
        case unsupportedVersion(Int)
    }

    /// Reads an archive's bytes.
    public static func read(_ data: Data) throws(ReadError) -> HelixArchive {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let archive: HelixArchive
        do {
            archive = try decoder.decode(HelixArchive.self, from: data)
        } catch {
            throw .unreadable(error.localizedDescription)
        }
        guard archive.version <= supportedVersion else { throw .unsupportedVersion(archive.version) }
        return archive
    }
}
