import Foundation
import SwiftData
import Testing
@testable import Core

/// The importer against a small archive written the way Helix 1 writes one (v2).
struct HelixImporterTests {

    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private let mac = DeviceIdentity(id: "mac", name: "Studio Mac")
    private let importDay = Date(timeIntervalSince1970: 1_795_000_000)
    /// Stands in for Editor's RTF converter, which needs AppKit.
    private let convert: HelixImporter.RichTextConverter = { rtf, comments in
        ("converted \(comments.count) \(rtf.count)", "words of \(rtf.count)")
    }

    init() throws {
        container = try CoreSchema.makeInMemoryContainer()
    }

    // Fixed ids, so the test can find each item.
    private let folderID = UUID(), childFolderID = UUID(), projectID = UUID(), noteID = UUID(), mdNoteID = UUID()
    private let dailyID = UUID(), welcomeID = UUID(), taskID = UUID(), trashedTaskID = UUID(), captureID = UUID()
    private let doneCaptureID = UUID(), pictureID = UUID(), profileDefaultID = UUID(), profileID = UUID()
    private let planID = UUID(), childPlanID = UUID(), devTaskID = UUID(), decisionID = UUID()
    private let issueID = UUID(), releaseID = UUID(), checklistID = UUID(), submissionID = UUID()

    private let created = "2026-10-01T09:00:00Z", edited = "2026-11-01T10:00:00Z"

    private func archiveJSON() throws -> Data {
        let picture = Data([1, 2, 3, 0xFF]).base64EncodedString()
        let json: [String: Any] = [
            "version": 2,
            "metadata": ["appName": "Helix", "appVersion": "1.0", "exportedAt": edited],
            "tags": [["name": "Bug"]],
            "projects": [["id": projectID.uuidString, "projectTitle": "App", "isArchived": false, "sortOrder": 0,
                          "createdAt": created, "updatedAt": edited]],
            "folders": [
                ["id": folderID.uuidString, "name": "Work", "isArchived": false, "sortOrder": 0, "createdAt": created],
                ["id": childFolderID.uuidString, "name": "Clients", "isArchived": false, "sortOrder": 1, "createdAt": created,
                 "parentFolderID": folderID.uuidString, "projectID": projectID.uuidString],
            ],
            "projectProfiles": [
                profile(profileDefaultID, "Default", shared: false, stack: "Swift"),
                profile(profileID, "NorthTrace", shared: true, stack: "SwiftData"),
            ],
            "notes": [
                note(noteID, "Plan", type: "Compose", content: "{\\rtf1 Hello [helix-image:\(pictureID.uuidString)]}\nHELIX_COMMENTS:[{\"location\":0,\"length\":5,\"text\":\"Hi\"}]",
                     extra: ["folderID": folderID.uuidString, "projectID": projectID.uuidString, "tagNames": ["bug"], "isPinned": true]),
                note(mdNoteID, "Ideas", type: "Brainstorm", content: "Look [helix-image:\(pictureID.uuidString)]"),
                note(dailyID, "2026-11-16", type: "Update", content: "Did things", extra: ["dailyDate": "2026-11-16"]),
                note(welcomeID, "Welcome to Helix", type: "Compose", content: "{\\rtf1 Hi}", extra: ["isWelcomeNote": true]),
            ],
            "attachments": [["id": pictureID.uuidString, "filename": "a.png", "mimeType": "image/png", "createdAt": created,
                             "noteID": noteID.uuidString, "data": picture]],
            "tasks": [
                task(taskID, "Call", extra: ["priority": 1, "isCompleted": true, "completedAt": edited,
                                             "folderID": folderID.uuidString, "tagNames": ["Bug"], "linkedNoteIDs": [noteID.uuidString]]),
                task(trashedTaskID, "Old", extra: ["isTrashed": true, "trashedAt": created]),
                task(captureID, "Whiteboard", extra: ["isJunkDrawer": true, "captureKind": "inspiration",
                                                      "notes": "Sketch\nhelix-capture-kind://inspiration\nhelix-capture-file://b.jpg"]),
                task(doneCaptureID, "Sorted", extra: ["isJunkDrawer": true, "isCompleted": true]),
            ],
            "capturePhotos": [["taskID": captureID.uuidString, "name": "b.jpg", "mimeType": "image/jpeg", "data": picture]],
            "buildPlans": [
                plan(planID, "Ship", status: "Hardening", extra: ["profileID": profileDefaultID.uuidString,
                                                                  "projectID": projectID.uuidString, "relatedNoteIDs": [mdNoteID.uuidString]]),
                plan(childPlanID, "Part", status: "Draft", extra: ["parentPlanID": planID.uuidString, "profileID": profileID.uuidString]),
            ],
            "devTasks": [["id": devTaskID.uuidString, "title": "Contrast check", "isCompleted": true, "isTechDebt": false,
                          "completedAt": edited, "createdAt": created, "buildPlanID": planID.uuidString,
                          "hardeningKey": "contrast", "promotedUserTaskID": taskID.uuidString]],
            "decisions": [["id": decisionID.uuidString, "title": "Use SwiftData", "rationale": "Sync", "statusRaw": "Superseded",
                           "decidedAt": created, "linkedPlanID": planID.uuidString]],
            "releases": [["id": releaseID.uuidString, "version": "1.0", "buildNumber": "7", "kindRaw": "First Release",
                          "stageRaw": "Ready to Submit", "releasedAt": edited, "whatsNew": "All new", "internalNotes": "",
                          "createdAt": created, "updatedAt": edited, "projectID": projectID.uuidString, "planIDs": [planID.uuidString],
                          "checklist": [["id": checklistID.uuidString, "title": "Screenshots", "isDone": true, "sortIndex": 3]],
                          "submissions": [["id": submissionID.uuidString, "submittedAt": created, "buildNumber": "7",
                                           "outcomeRaw": "Rejected", "guidelines": "2.1", "appleMessage": "Crash",
                                           "resolution": "Fixed", "resolvedAt": edited, "decidedAt": edited]]]],
            "issueLogs": [["id": issueID.uuidString, "title": "Crash", "notes": "On launch", "resolution": "Fixed",
                           "statusRaw": "Resolved", "isTechDebt": true, "severityRaw": 1, "createdAt": created,
                           "resolvedAt": edited, "linkedPlanID": planID.uuidString, "decisionID": decisionID.uuidString,
                           "projectID": projectID.uuidString, "releaseID": releaseID.uuidString]],
        ]
        return try JSONSerialization.data(withJSONObject: json)
    }

    private func note(_ id: UUID, _ title: String, type: String, content: String, extra: [String: Any] = [:]) -> [String: Any] {
        ["id": id.uuidString, "noteTitle": title, "content": content, "noteType": type, "isPinned": false,
         "isTrashed": false, "sortIndex": 0, "createdAt": created, "updatedAt": edited, "tagNames": [String]()]
            .merging(extra) { _, new in new }
    }

    private func task(_ id: UUID, _ title: String, extra: [String: Any] = [:]) -> [String: Any] {
        ["id": id.uuidString, "taskTitle": title, "priority": 4, "isCompleted": false, "isFlagged": false,
         "isJunkDrawer": false, "isTrashed": false, "createdAt": created, "updatedAt": edited, "sortIndex": 0,
         "tagNames": [String](), "linkedNoteIDs": [String]()]
            .merging(extra) { _, new in new }
    }

    private func profile(_ id: UUID, _ name: String, shared: Bool, stack: String) -> [String: Any] {
        ["id": id.uuidString, "name": name, "isShared": shared, "techStack": stack, "conventions": "",
         "preferredPatterns": "", "constraints": "", "createdAt": created, "updatedAt": edited]
    }

    private func plan(_ id: UUID, _ title: String, status: String, extra: [String: Any] = [:]) -> [String: Any] {
        ["id": id.uuidString, "title": title, "whatBuilding": "W", "whyBuilding": "Y", "openQuestions": "",
         "doneCriteria": "D", "context": "", "statusRaw": status, "createdAt": created, "updatedAt": edited]
            .merging(extra) { _, new in new }
    }

    private func importOnce() throws -> HelixImporter.Report {
        let archive = try HelixArchive.read(try archiveJSON())
        let report = HelixImporter(context: context, device: mac, now: importDay, convertRichText: convert).run(archive)
        try context.save()
        return report
    }

    private func fetch<T: PersistentModel>(_ type: T.Type) throws -> [T] { try context.fetch(FetchDescriptor<T>()) }
    private func one<T: PersistentModel & SyncedRecord>(_ type: T.Type, _ id: UUID) throws -> T {
        try #require(try fetch(type).first { $0.id == id })
    }

    @Test func notesComeAcrossWithTheirTextLinksAndDates() throws {
        let report = try importOnce()
        #expect(report.imported["Note"] == 3)
        #expect(report.leftOut["Note"] == 1)       // the Welcome note
        let rich = try one(Note.self, noteID)
        #expect(rich.type == .compose)
        #expect(rich.content.hasPrefix("converted 1 "))   // comments handed to the converter
        #expect(rich.plainText.hasPrefix("words of "))    // the converter's words are kept
        #expect(rich.folder?.id == folderID)
        #expect(rich.project?.id == projectID)
        #expect(rich.sortedTags.map(\.name) == ["bug"])   // tag names are stored lower-cased
        #expect(rich.isPinned)
        #expect(rich.attachments?.first?.id == pictureID)
        #expect(rich.attachments?.first?.data == Data([1, 2, 3, 0xFF]))
        #expect(rich.updatedAt == ISO8601DateFormatter().date(from: edited))
        #expect(rich.contentEditedByDeviceID == "mac")

        let markdown = try one(Note.self, mdNoteID)
        #expect(markdown.type == .brainstorm)
        #expect(markdown.content == "Look ![](northtrace://picture/\(pictureID.uuidString))")
        #expect(markdown.plainText == markdown.content)   // Markdown is its own plain text
        let daily = try one(Note.self, dailyID)
        #expect(daily.dailyKey == "2026-11-16")
        #expect(daily.type == .note)
    }

    @Test func foldersProjectsTagsAndConstitutions() throws {
        _ = try importOnce()
        #expect(try one(Folder.self, childFolderID).parent?.id == folderID)
        #expect(try one(Folder.self, childFolderID).project?.id == projectID)
        #expect(try fetch(Core.Tag.self).count == 1)
        // Helix's "Default" filled NorthTrace's Default instead of becoming a second one.
        let constitutions = try fetch(Constitution.self)
        #expect(constitutions.count == 2)
        let fallback = try one(Constitution.self, Constitution.defaultID)
        #expect(fallback.techStack == "Swift")
        #expect(try one(Constitution.self, profileID).isShared)
        #expect(try one(BuildPlan.self, planID).constitution?.id == Constitution.defaultID)
    }

    @Test func tasksAndCaptures() throws {
        let report = try importOnce()
        #expect(report.imported["Task"] == 2)
        #expect(report.imported["Capture"] == 2)
        let task = try one(UserTask.self, taskID)
        #expect(task.priority == .urgent)
        #expect(task.isCompleted)
        #expect(task.completedAt == ISO8601DateFormatter().date(from: edited))
        #expect(task.linkedNotes?.first?.id == noteID)
        #expect(task.folder?.id == folderID)
        // Helix's Trash lands in NorthTrace's Trash dated the import day.
        #expect(try one(UserTask.self, trashedTaskID).deletedAt == importDay)

        let capture = try one(Capture.self, captureID)
        #expect(capture.kind == .inspiration)
        #expect(capture.text == "Whiteboard\nSketch")
        #expect(capture.pictures?.count == 1)
        #expect(capture.pictures?.first?.id == HelixImporter.pictureID(task: captureID, name: "b.jpg"))
        #expect(!capture.isInTrash)
        #expect(try one(Capture.self, doneCaptureID).isInTrash)   // done in Helix = sorted
    }

    @Test func theDevModuleKeepsItsStatesAndLinks() throws {
        _ = try importOnce()
        let plan = try one(BuildPlan.self, planID)
        #expect(plan.status == .hardening)
        #expect(plan.relatedNotes?.first?.id == mdNoteID)
        #expect(plan.project?.id == projectID)
        let child = try one(BuildPlan.self, childPlanID)
        #expect(child.status == .shaping)
        #expect(child.parent?.id == planID)

        let devTask = try one(DevTask.self, devTaskID)
        #expect(devTask.hardeningCheck == .contrast)
        #expect(devTask.isCompleted)
        #expect(devTask.buildPlan?.id == planID)
        #expect(devTask.promotedTask?.id == taskID)

        let decision = try one(Decision.self, decisionID)
        #expect(decision.status == .replaced)
        #expect(decision.plan?.id == planID)

        let release = try one(Release.self, releaseID)
        #expect(release.stage == .readyToSubmit)
        #expect(release.releasedAt == ISO8601DateFormatter().date(from: edited))
        #expect(release.plans?.first?.id == planID)
        #expect(release.checklist?.first?.isDone == true)
        #expect(release.checklist?.first?.sortIndex == 3)
        #expect(release.submissions?.first?.outcome == .rejected)
        #expect(release.submissions?.first?.resolvedAt == ISO8601DateFormatter().date(from: edited))

        let issue = try one(IssueLog.self, issueID)
        #expect(issue.status == .resolved)
        #expect(issue.resolvedAt == ISO8601DateFormatter().date(from: edited))
        #expect(issue.severity == .critical)
        #expect(issue.resolution == "Fixed")
        #expect(issue.decision?.id == decisionID)
        #expect(issue.release?.id == releaseID)
        #expect(issue.project?.id == projectID)
    }

    @Test func importingTwiceSkipsEverything() throws {
        let first = try importOnce()
        let note = try one(Note.self, noteID)
        note.title = "Renamed in NorthTrace"
        try context.save()

        let second = try importOnce()
        #expect(second.totalImported == 1)   // only the Default Constitution is filled again (a no-op)
        #expect(second.skipped["Note"] == first.imported["Note"])
        #expect(second.skipped["Capture"] == 2)
        #expect(try one(Note.self, noteID).title == "Renamed in NorthTrace")
        #expect(try fetch(Note.self).count == 3)
        #expect(try fetch(NoteAttachment.self).count == 2)
    }

    @Test func versionsTheImporterDoesntKnowAreRefused() throws {
        let future = Data(#"{"version": 3, "metadata": {"appName": "Helix", "appVersion": "9", "exportedAt": "2027-01-01T00:00:00Z"}}"#.utf8)
        #expect(throws: HelixArchive.ReadError.unsupportedVersion(3)) { try HelixArchive.read(future) }
        #expect(throws: HelixArchive.ReadError.self) { try HelixArchive.read(Data("not json".utf8)) }
    }
}
