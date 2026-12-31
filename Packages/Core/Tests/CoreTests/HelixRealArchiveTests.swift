import Foundation
import SwiftData
import Testing
@testable import Core

/// The Phase 3 checkpoint: a real Helix 1 archive imports, and every item is accounted for.
/// The archive is personal data, so it never goes in the repo: the test reads the file named by
/// `NORTHTRACE_HELIX_ARCHIVE`, or the newest `.helix` in ~/Desktop/Helix_Backups, and skips
/// when there's none. Rich text uses a stand-in converter here (Editor's tests cover the RTF).
struct HelixRealArchiveTests {

    nonisolated static var archiveURL: URL? {
        if let path = ProcessInfo.processInfo.environment["NORTHTRACE_HELIX_ARCHIVE"] {
            return URL(filePath: path)
        }
        let folder = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Desktop/Helix_Backups")
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files.filter { $0.pathExtension == "helix" }.max { lhs, rhs in
            let date = { (url: URL) in (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast }
            return date(lhs) < date(rhs)
        }
    }

    @Test(.enabled(if: archiveURL != nil, "No Helix archive on this Mac"))
    func everyItemIsAccountedFor() throws {
        let url = try #require(Self.archiveURL)
        let archive = try HelixArchive.read(try Data(contentsOf: url))
        let container = try CoreSchema.makeInMemoryContainer()
        let context = container.mainContext
        let report = HelixImporter(
            context: context, device: DeviceIdentity(id: "test", name: "Test"),
            convertRichText: { rtf, _ in (rtf, rtf) }
        ).run(archive)
        try context.save()
        func count<T: PersistentModel>(_ type: T.Type) throws -> Int { try context.fetchCount(FetchDescriptor<T>()) }

        let notes = archive.notes ?? [], tasks = archive.tasks ?? []
        let welcome = notes.filter { $0.isWelcomeNote == true }.count
        #expect(report.imported["Note", default: 0] + welcome == notes.count)
        #expect(try count(Note.self) == notes.count - welcome)
        #expect(try count(UserTask.self) == tasks.filter { !$0.isJunkDrawer }.count)
        #expect(try count(Capture.self) == tasks.filter(\.isJunkDrawer).count)
        #expect(try count(Project.self) == (archive.projects ?? []).count)
        #expect(try count(Folder.self) == (archive.folders ?? []).count)
        #expect(try count(Core.Tag.self) == Set((archive.tags ?? []).map { Core.Tag.normalizedName($0.name) }).count)
        #expect(try count(BuildPlan.self) == (archive.buildPlans ?? []).count)
        #expect(try count(DevTask.self) == (archive.devTasks ?? []).count)
        #expect(try count(Decision.self) == (archive.decisions ?? []).count)
        #expect(try count(IssueLog.self) == (archive.issueLogs ?? []).count)
        #expect(try count(Release.self) == (archive.releases ?? []).count)
        // Helix's Default profile merges into NorthTrace's Default instead of adding one.
        let profiles = archive.projectProfiles ?? []
        let mergedDefault = profiles.contains { $0.name == "Default" } ? 1 : 0
        #expect(try count(Constitution.self) == profiles.count - mergedDefault + 1)
        // Every picture and capture photo arrives, and every note picture sits on its note.
        #expect(try count(NoteAttachment.self) == (archive.attachments ?? []).count + (archive.capturePhotos ?? []).count)
        let byID = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<Note>()).map { ($0.id, $0) })
        for picture in archive.attachments ?? [] {
            guard let noteID = picture.noteID, let note = byID[noteID] else { continue }
            #expect(note.attachments?.contains { $0.id == picture.id } == true, "Picture \(picture.id) isn't on its note")
        }
        // Each daily note keeps its day.
        for payload in notes where payload.dailyDate != nil {
            #expect(byID[payload.id]?.dailyKey == payload.dailyDate)
        }

        // A second import adds nothing.
        let again = HelixImporter(context: context, device: DeviceIdentity(id: "test", name: "Test"),
                                  convertRichText: { rtf, _ in (rtf, rtf) }).run(archive)
        try context.save()
        #expect(again.totalImported == mergedDefault)
        #expect(try count(Note.self) == notes.count - welcome)
    }
}
